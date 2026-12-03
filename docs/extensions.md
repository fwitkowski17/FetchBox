# Extensions

Open **Extensions** in the side menu (above Settings). There are two ways in: the **Store**, which lists the extensions that ship with FetchBox and the community catalog, and **Install from file** for a ZIP (or copy an extension folder into `plugins/` inside the data folder and press **Rescan**). Before anything is installed you see what the extension asks for (the programs it can run, where it downloads them from, the events it receives...), and you approve it; an extension that changes on disk is switched off until you look at it again. Settings of an extension are in **Settings > Extensions** (or a tab of its own).

What ships with FetchBox:

- **Webhook notifications**: a request to an address of your choice (ntfy, Home Assistant, Gotify, n8n...) when a download finishes or fails, with a test button.

Extensions with a repository of their own:

- **[YouTube Downloader](https://github.com/fwitkowski17/youtube-downloader)**: paste a YouTube, Vimeo, SoundCloud, Dailymotion or Twitch link (a video, a playlist or a channel; more sites can be added in its settings) and choose the quality in the add dialog: best (video and audio merged), up to 720p, a single file, audio only or MP3. It downloads yt-dlp (and, for merging and MP3, ffmpeg) by itself when you switch it on, checking them by SHA-256; **Update** fetches the newest yt-dlp, which sites make necessary now and then. Mind the terms of the sites and the law: download only what you have the right to. Install it with **Install from file** from the ZIP of its latest release.

> [!NOTE]
> **Upgrading from FetchBox 0.9.1 or older?** The extension "Video sites (yt-dlp)" used to ship with FetchBox. It is now YouTube Downloader, a project of its own with another id, so it is not updated in place: after the upgrade the old card shows that it was made for an older FetchBox. Remove it in **Extensions** and install YouTube Downloader from its release ZIP; its settings start fresh.

> [!CAUTION]
> **An extension runs programs on the machine with the rights of FetchBox**, so install only what you trust. For that reason extensions are **off while `--no-auth` is used**, and `--plugins off` switches them off entirely. In the Docker image (which has no shell or interpreter) an extension can only run programs it brings or downloads itself.

Writing one needs no SDK: a folder with a `plugin.json`. The [guide for extension authors](../plugins/README.md) covers the manifest, dependencies, resolvers, hooks, a long-running program, the interface and the store (which is also where metrics for VictoriaMetrics and an MCP bridge would fit).
