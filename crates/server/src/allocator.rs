//! The memory allocator of the binary (SPEC 6.13, "Resources").
//!
//! The BitTorrent engine does its disk work on over a hundred threads. An allocator that keeps freed
//! memory per thread holds hundreds of MB with a few MB in use: mimalloc does, and glibc with its
//! default of an arena for each. So the system's allocator is used, with glibc limited to two arenas
//! shared by all threads. musl's keeps nothing per thread and needs no setting.

/// Set the allocator up. Call it before the first thread is started: arenas that exist stay.
pub fn init() {
    #[cfg(all(target_os = "linux", target_env = "gnu"))]
    {
        // SAFETY: `mallopt` only sets a parameter of malloc; no other thread is running yet.
        let accepted = unsafe { libc::mallopt(libc::M_ARENA_MAX, 2) };
        debug_assert_eq!(accepted, 1, "glibc refused M_ARENA_MAX");
    }
}
