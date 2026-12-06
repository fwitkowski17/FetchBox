<script lang="ts">
  import { onMount, tick, untrack } from 'svelte';
  import { fade, fly, scale } from 'svelte/transition';
  import { setUnauthorizedHandler } from './lib/api/client';
  import AddDownloadDialog from './lib/components/AddDownloadDialog.svelte';
  import AddTorrentDialog from './lib/components/AddTorrentDialog.svelte';
  import DeleteTorrentDialog from './lib/components/DeleteTorrentDialog.svelte';
  import ConfirmHost from './lib/components/ConfirmHost.svelte';
  import ConnectionOverlay from './lib/components/ConnectionOverlay.svelte';
  import DeleteDownloadDialog from './lib/components/DeleteDownloadDialog.svelte';
  import Icon from './lib/components/Icon.svelte';
  import InstallPluginDialog from './lib/components/InstallPluginDialog.svelte';
  import PluginDialogHost from './lib/components/PluginDialogHost.svelte';
  import ResumeSpaceDialog from './lib/components/ResumeSpaceDialog.svelte';
  import SpeedLimitDialog from './lib/components/SpeedLimitDialog.svelte';
  import Sidebar from './lib/components/Sidebar.svelte';
  import Toasts from './lib/components/Toasts.svelte';
  import UpdateDialog from './lib/components/UpdateDialog.svelte';
  import { i18n, t } from './lib/i18n';
  import { addDialog } from './lib/stores/addDialog.svelte';
  import { addTorrentDialog } from './lib/stores/addTorrentDialog.svelte';
  import { auth } from './lib/stores/auth.svelte';
  import { updateNotice } from './lib/stores/updateNotice.svelte';
  import { version } from './lib/stores/version.svelte';
  import { disk } from './lib/stores/disk.svelte';
  import { downloads } from './lib/stores/downloads.svelte';
  import { media } from './lib/stores/media.svelte';
  import { route } from './lib/stores/route';
  import { selection } from './lib/stores/selection.svelte';
  import { settings } from './lib/stores/settings.svelte';
  import { theme } from './lib/stores/theme.svelte';
  import { torrents } from './lib/stores/torrents.svelte';
  import { summarize } from './lib/util/downloads';
  import { motion } from './lib/util/motion';
  import Downloads from './routes/Downloads.svelte';
  import Extensions from './routes/Extensions.svelte';
  import Login from './routes/Login.svelte';
  import Settings from './routes/Settings.svelte';
  import Stats from './routes/Stats.svelte';
  import Torrents from './routes/Torrents.svelte';
  import Setup from './routes/Setup.svelte';

  /** Old links and bookmarks to `#/add` now open the dialog over the list. */
  function openLegacyAddLink(): void {
    if (location.hash !== '#/add') return;
    history.replaceState(null, '', '#/');
    addDialog.show();
  }

  onMount(() => {
    openLegacyAddLink();
    theme.init();
    setUnauthorizedHandler(() => auth.expire());
  });

  // Data is only fetched (and the event stream only open) while signed in.
  $effect(() => {
    if (auth.state === 'ready') {
      untrack(() => {
        downloads.start({
          onClosed: () => void auth.check(),
          onSettings: (s) => settings.received(s),
        });
        if (!settings.value) void settings.load();
        disk.start();
      });
    } else {
      untrack(() => {
        downloads.stop();
        settings.clear();
        disk.stop();
      });
    }
  });

  // After signing in, the app looks once whether a new version is out and, unless the user has put
  // that off, says so. Signing out starts over.
  $effect(() => {
    if (auth.state === 'ready') {
      untrack(() => void version.load().then((info) => updateNotice.announce(info)));
    } else {
      untrack(() => updateNotice.reset());
    }
  });

  const summary = $derived(summarize(downloads.items));

  // The disk figures depend on which downloads exist and which are still unfinished: refresh when a
  // download is added, finishes, fails or is removed (not on every progress tick).
  const diskKey = $derived(
    `${downloads.items.length}/${downloads.items.filter((d) => d.status !== 'downloading' && d.status !== 'queued').length}`,
  );
  $effect(() => {
    void diskKey;
    if (auth.state === 'ready') untrack(() => void disk.refresh());
  });

  // Current speed in the tab title, handy when the tab is in the background.
  $effect(() => {
    document.title = summary.active > 0 ? `↓ ${i18n.speed(summary.speed)} · FetchBox` : 'FetchBox';
  });

  // ---- the menu: a permanent panel on wide screens, a drawer on narrow ones
  let menuOpen = $state(false);
  let menuButton: HTMLButtonElement | undefined = $state();
  let sidebar: HTMLElement | undefined = $state();

  async function openMenu(): Promise<void> {
    menuOpen = true;
    await tick();
    sidebar?.querySelector<HTMLElement>('a, button')?.focus();
  }

  async function closeMenu(): Promise<void> {
    if (!menuOpen) return;
    menuOpen = false;
    // The page behind the drawer is `inert` until the DOM updates; focus cannot enter it before.
    await tick();
    menuButton?.focus();
  }

  // Going to another page, or widening the window, leaves nothing to close.
  $effect(() => {
    void $route;
    if (media.desktop) untrack(() => (menuOpen = false));
  });

  const drawerOpen = $derived(menuOpen && !media.desktop);
</script>

<svelte:window onhashchange={openLegacyAddLink} onkeydown={(e) => e.key === 'Escape' && drawerOpen && closeMenu()} />

{#if auth.state === 'loading' || auth.state === 'offline'}
  <!-- Offline at start: the connection dialog (after a moment) says what is wrong and retries. -->
  <p class="grid min-h-dvh place-content-center text-muted" role="status">{t('common.loading')}</p>
{:else if auth.wizard}
  <!-- Also while signed in: the wizard continues after the account step. -->
  <Setup />
{:else if auth.state === 'login'}
  <Login />
{:else}
  <div class="min-h-dvh lg:grid lg:grid-cols-[var(--sidebar-w)_minmax(0,1fr)]">
    <Sidebar
      bind:el={sidebar}
      open={drawerOpen}
      inert={!media.desktop && !menuOpen}
      onclose={closeMenu}
    />
    {#if drawerOpen}
      <button
        transition:fade={{ duration: motion(160) }}
        class="fixed inset-0 z-30 cursor-default bg-backdrop"
        tabindex="-1"
        aria-label={t('nav.close')}
        data-part="scrim"
        onclick={closeMenu}
      ></button>
    {/if}

    <div class="dashboard-shell min-w-0" inert={drawerOpen} data-part="content">
      <!-- Opaque on purpose: a `backdrop-filter` would make the bar the containing block of
           fixed-position descendants and break them. -->
      <header
        class="sticky top-0 z-20 flex h-(--header-h) items-center gap-2 border-b border-border bg-surface px-2 pt-[env(safe-area-inset-top)] lg:hidden"
        data-part="topbar"
      >
        <button
          bind:this={menuButton}
          class="btn icon ghost"
          aria-label={t('nav.open')}
          aria-controls="sidebar"
          aria-expanded={drawerOpen}
          onclick={openMenu}
        >
          <Icon name="menu" />
        </button>
        <span class="flex min-w-0 items-center gap-2.5 font-bold tracking-tight">
          <span
            class="grid size-7.5 shrink-0 place-items-center rounded-lg bg-accent text-accent-contrast shadow-[0_2px_10px_-2px_color-mix(in_oklab,var(--accent)_55%,transparent)]"
          >
            <Icon name="down" size={16} />
          </span>
          <span class="truncate">FetchBox</span>
        </span>
        <span class="flex-1"></span>
        {#if summary.active > 0}
          <span
            class="inline-flex shrink-0 items-center gap-1.5 rounded-full bg-accent-soft px-2.5 py-1 text-xs font-semibold text-accent ring-1 ring-inset ring-accent/20 tabular-nums"
            title={t('app.totalSpeed')}
          >
            <span class="size-1.5 animate-pulse rounded-full bg-accent"></span>
            ↓ {i18n.speed(summary.speed)}
          </span>
        {/if}
      </header>

      <main class="mx-auto max-w-[76rem] px-4 pt-4 pb-[calc(5.5rem+env(safe-area-inset-bottom))] lg:px-8 lg:pt-6 lg:pb-12">
        {#key $route}
          <div in:fly={{ y: 8, duration: motion(180) }}>
            {#if $route === 'downloads'}
              <Downloads />
            {:else if $route === 'torrents'}
              <Torrents />
            {:else if $route === 'stats'}
              <Stats />
            {:else if $route === 'extensions'}
              <Extensions />
            {:else}
              <Settings />
            {/if}
          </div>
        {/key}
      </main>
    </div>

    {#if !media.desktop && ($route === 'downloads' || ($route === 'torrents' && torrents.selectedId === null)) && !selection.active}
      <button
        in:scale={{ start: 0.6, duration: motion(200) }}
        out:fade={{ duration: motion(120) }}
        class="fixed right-[calc(1rem+env(safe-area-inset-right))] bottom-[calc(1rem+env(safe-area-inset-bottom))] z-10 grid size-14 place-items-center rounded-full bg-accent text-accent-contrast shadow-lg transition-transform active:scale-90"
        aria-label={t($route === 'torrents' ? 'torrents.add' : 'nav.add')}
        title={t($route === 'torrents' ? 'torrents.add' : 'nav.add')}
        data-part="fab"
        onclick={() => ($route === 'torrents' ? addTorrentDialog.show() : addDialog.show())}
      >
        <Icon name="plus" size={26} />
      </button>
    {/if}
  </div>

  <AddDownloadDialog />
  <AddTorrentDialog />
  <DeleteTorrentDialog />
  <DeleteDownloadDialog />
  <SpeedLimitDialog />
  <UpdateDialog />
  <InstallPluginDialog />
  <PluginDialogHost />
{/if}

<!-- Outside the screens above: it must also cover the login screen and the first-run wizard. -->
<ConnectionOverlay />
<ConfirmHost />
<ResumeSpaceDialog />
<Toasts />
