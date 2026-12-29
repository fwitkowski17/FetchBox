# librqbit 9.0.1, patched for FetchBox

This is the crate from crates.io (Apache-2.0, by Igor Katson, <https://github.com/ikatson/rqbit>) without
its `webui`, `resources` and `examples` folders (FetchBox does not switch on the `webui` feature, and the
crate's own tests are not run here), with **one change**, in `src/limits.rs` (marked `FetchBox patch`):

- Upstream's limiter holds one second's worth of bytes, and the engine asks it for a whole block (16 KiB)
  at once. With a limit below 16 KiB/s that is an error instead of a wait: the upload scheduler of the
  torrent ended for good, and downloading dropped the peers. The limiter now holds at least one block.
  The rate stays the one that was set: 125 B/s sends one block in about two minutes.
- Such waits are long, so changing the limit now also applies to those who are already waiting.

It is used through `[patch.crates-io]` in the workspace `Cargo.toml`. Drop the patch (and this folder) as
soon as upstream handles limits below one block.
