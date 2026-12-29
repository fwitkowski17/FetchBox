//! Freed memory must go back to the system, or at least be shared, however many threads touched it.
//!
//! The BitTorrent engine writes every block from whichever runtime thread is free, over a hundred of
//! them, and they stay parked for the next one. An allocator that keeps memory per thread then holds
//! hundreds of megabytes nobody uses. A test of its own, so that nothing else allocates in the process.
#![cfg(target_os = "linux")]

#[path = "../src/allocator.rs"]
mod allocator;

use std::hint::black_box;
use std::sync::{Arc, Barrier};

const THREADS: usize = 150;
const LIMIT_KB: usize = 40 * 1024;

fn anonymous_kb() -> usize {
    let status = std::fs::read_to_string("/proc/self/status").unwrap();
    let line = status.lines().find(|l| l.starts_with("RssAnon:")).unwrap();
    line.split_whitespace().nth(1).unwrap().parse().unwrap()
}

#[test]
fn idle_threads_do_not_keep_freed_memory() {
    allocator::init();
    let before = anonymous_kb();
    let done = Arc::new(Barrier::new(THREADS + 1));
    let leave = Arc::new(Barrier::new(THREADS + 1));
    let threads: Vec<_> = (0..THREADS)
        .map(|_| {
            let (done, leave) = (done.clone(), leave.clone());
            std::thread::spawn(move || {
                for size in [512, 1500, 4 << 10, 16 << 10, 32 << 10, 64 << 10, 256 << 10] {
                    let blocks: Vec<Vec<u8>> = (0..4).map(|_| vec![1u8; size]).collect();
                    black_box(&blocks);
                }
                done.wait();
                leave.wait();
            })
        })
        .collect();
    done.wait();
    let held = anonymous_kb().saturating_sub(before);
    leave.wait();
    for thread in threads {
        thread.join().unwrap();
    }
    assert!(held < LIMIT_KB, "{THREADS} idle threads hold {held} KB");
}
