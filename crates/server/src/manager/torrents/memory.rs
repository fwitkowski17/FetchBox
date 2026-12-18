//! Release unused allocator pages after a burst of torrent activity. Optional diagnostics
//! distinguish process memory from the cgroup's file cache.
use std::collections::HashMap;
use std::fs;
use std::path::{Component, Path, PathBuf};
use std::time::{Duration, Instant};

use super::{Id, Manager, TorrentStatus};

#[derive(Default)]
pub(super) struct Monitor {
    reclaim: Reclaim,
    last: Option<Instant>,
    session: bool,
    states: HashMap<Id, TorrentStatus>,
}

/// Wait for Tokio's temporary blocking workers to exit (normally after 10 s).
/// Run once per burst, even when completed torrents keep seeding.
#[derive(Default)]
struct Reclaim {
    previous: Option<usize>,
    last_busy: Option<Instant>,
}

impl Reclaim {
    fn due(&mut self, now: Instant, count: Option<usize>, busy: bool) -> bool {
        let changed = self.previous != count;
        self.previous = count;
        if count.is_none() {
            self.last_busy = None;
        } else if busy || changed {
            self.last_busy = Some(now);
        } else if self
            .last_busy
            .is_some_and(|t| now.duration_since(t) >= Duration::from_secs(15))
        {
            self.last_busy = None;
            return true;
        }
        false
    }
}

impl Monitor {
    pub(super) fn observe(&mut self, manager: &Manager) {
        let session = manager.engine_now().is_some();
        let debug = tracing::enabled!(target: "torrent_memory", tracing::Level::DEBUG);
        if !session && !debug {
            self.reclaim = Reclaim::default();
            return;
        }
        let torrents = manager
            .torrents
            .last
            .lock()
            .unwrap_or_else(|e| e.into_inner());
        let busy = torrents.values().any(|t| {
            matches!(
                t.status,
                TorrentStatus::Checking | TorrentStatus::Downloading
            )
        });
        if self
            .reclaim
            .due(Instant::now(), session.then_some(torrents.len()), busy)
        {
            tokio::task::spawn_blocking(|| {
                // SAFETY: mi_collect takes only a boolean, can run on any thread and
                // only releases unused memory managed by the linked global allocator.
                unsafe { libmimalloc_sys::mi_collect(true) };
                tracing::debug!(target: "torrent_memory", "released unused allocator pages");
            });
        }
        if !debug {
            return;
        }
        if self
            .last
            .is_some_and(|t| t.elapsed() < Duration::from_secs(60))
            && session == self.session
            && torrents.len() == self.states.len()
            && torrents
                .iter()
                .all(|(id, t)| self.states.get(id) == Some(&t.status))
        {
            return;
        }
        self.last = Some(Instant::now());
        self.session = session;
        self.states = torrents.iter().map(|(&id, t)| (id, t.status)).collect();
        let connected: u64 = torrents
            .values()
            .map(|t| u64::from(t.peers_connected))
            .sum();
        let known: u64 = torrents.values().map(|t| u64::from(t.peers_known)).sum();
        let seeding = torrents
            .values()
            .filter(|t| t.status == TorrentStatus::Seeding)
            .count();
        let downloading = torrents
            .values()
            .filter(|t| t.status == TorrentStatus::Downloading)
            .count();
        drop(torrents);
        let magnets = manager.fetching().len();
        let status = fs::read_to_string("/proc/self/status").unwrap_or_default();
        let fds = fs::read_dir("/proc/self/fd")
            .ok()
            .map(|entries| entries.count().saturating_sub(1));
        let group = fs::read_to_string("/proc/self/cgroup")
            .ok()
            .and_then(|s| cgroup(&s));
        let read = |file: &str| fs::read_to_string(group.as_ref()?.join(file)).ok();
        let current = read("memory.current").and_then(|s| s.trim().parse::<u64>().ok());
        let stat = read("memory.stat").unwrap_or_default();
        tracing::debug!(target: "torrent_memory",
            session, torrents = self.states.len(), downloading, seeding, connected, known, magnets,
            rss_kib = field(&status, "VmRSS:"), anon_kib = field(&status, "RssAnon:"),
            file_kib = field(&status, "RssFile:"), threads = field(&status, "Threads:"), fds,
            cgroup_bytes = current, cgroup_anon_bytes = field(&stat, "anon"),
            cgroup_file_bytes = field(&stat, "file"), "BitTorrent memory");
    }
}

fn field(text: &str, name: &str) -> Option<u64> {
    text.lines().find_map(|line| {
        let mut words = line.split_whitespace();
        if words.next()? != name {
            return None;
        }
        words.next()?.parse().ok()
    })
}

fn cgroup(text: &str) -> Option<PathBuf> {
    let path = Path::new(text.lines().find_map(|s| s.strip_prefix("0::/"))?);
    path.components()
        .all(|c| matches!(c, Component::Normal(_)))
        .then(|| Path::new("/sys/fs/cgroup").join(path))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn release_once_after_downloads_stop_even_while_seeding() {
        let mut r = Reclaim::default();
        let start = Instant::now();
        let mut tick = |secs, count, busy| r.due(start + Duration::from_secs(secs), count, busy);
        assert!(!tick(0, None, false));
        assert!(!tick(1, Some(1), true));
        assert!(!tick(20, Some(1), true));
        assert!(!tick(34, Some(1), false));
        assert!(tick(35, Some(1), false));
        assert!(!tick(60, Some(1), false));
        assert!(!tick(61, Some(0), false));
        assert!(tick(76, Some(0), false));
        assert!(!tick(120, None, false));
    }

    #[test]
    fn memory_sources_are_optional_and_match_exact_keys() {
        assert_eq!(field("VmRSS:\t123 kB\n", "VmRSS:"), Some(123));
        assert_eq!(field("file_mapped 12\nfile 42", "file"), Some(42));
        assert_eq!(field("", "anon"), None);
        assert_eq!(cgroup("0::/"), Some("/sys/fs/cgroup".into()));
        assert_eq!(
            cgroup("0::/system.slice/fetchbox.service\n"),
            Some("/sys/fs/cgroup/system.slice/fetchbox.service".into())
        );
        assert_eq!(cgroup("0::/../other"), None);
        assert_eq!(cgroup("1:memory:/"), None);
    }
}
