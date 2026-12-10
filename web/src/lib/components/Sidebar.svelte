<script lang="ts">
  import { CATEGORIES, type Category } from '../api/types';
  import { i18n, t } from '../i18n';
  import { downloads } from '../stores/downloads.svelte';
  import { plugins } from '../stores/plugins.svelte';
  import { prefs } from '../stores/prefs.svelte';
  import { torrents } from '../stores/torrents.svelte';
  import { attentionCount } from '../util/plugins';
  import { TORRENT_GROUPS, countTorrentGroups, summarizeTorrents, type TorrentGroup } from '../util/torrents';
  import { route, routes, type Route } from '../stores/route';
  import { theme, type ThemePref } from '../stores/theme.svelte';
  import { GROUPS, countCategories, countGroups, summarize, type Group } from '../util/downloads';
  import { GROUP_COLOR, GROUP_ICON, TORRENT_GROUP_COLOR, TORRENT_GROUP_ICON } from '../util/groupStyle';
  import CategoryIcon from './CategoryIcon.svelte';
  import DiskRing from './DiskRing.svelte';
  import Icon, { type IconName } from './Icon.svelte';

  interface Props {
    /** Drawer state; only matters below the desktop breakpoint. */
    open: boolean;
    /** Takes the panel out of reach (focus and screen readers) while it is a closed drawer. */
    inert: boolean;
    onclose: () => void;
    el?: HTMLElement | undefined;
  }

  let { open, inert, onclose, el = $bindable() }: Props = $props();

  // One look for navigation links and filter buttons. `aria-pressed` / `aria-current` mark the
  // selected one, so no extra class juggling is needed.
  const ITEM =
    'group flex min-h-9 w-full items-center gap-2.5 rounded-xl px-3 py-1.5 text-left text-sm font-medium text-text no-underline transition-[background-color,color] duration-150 hover:bg-surface-2 aria-pressed:bg-accent-soft aria-pressed:font-semibold aria-pressed:text-accent aria-[current=page]:bg-accent-soft aria-[current=page]:font-semibold aria-[current=page]:text-accent';
  const COUNT =
    'ml-auto rounded-full bg-surface-2/80 px-2 py-0.5 text-xs font-medium text-muted tabular-nums transition-colors group-aria-pressed:bg-accent/15 group-aria-pressed:text-accent';
  const HEADING = 'mb-1.5 px-3 text-[0.68rem] font-bold tracking-[0.12em] text-muted/85 uppercase';
  // Downloads and torrents are the two sections, chosen at the top; the lists are reached through
  // their status filters ("All"). Only the other pages are links down here, above the disk ring.
  const pageRoutes = routes.filter((r) => r.id !== 'downloads' && r.id !== 'torrents');
  const SECTIONS = routes.filter((r) => r.id === 'downloads' || r.id === 'torrents');
  const attention = $derived(attentionCount(plugins.items));
  const NAV_ICONS: Record<Route, IconName> = {
    downloads: 'list',
    torrents: 'magnet',
    stats: 'chart',
    extensions: 'puzzle',
    settings: 'sliders',
  };
  const THEME_ICONS: Record<ThemePref, IconName> = {
    system: 'monitor',
    light: 'sun',
    dark: 'moon',
    black: 'contrast',
  };

  /** The filters belong to a list: on the other pages none of them is marked as current. */
  const onList = $derived($route === 'downloads');
  const onTorrents = $derived($route === 'torrents');
  // Statistics and Settings belong to neither list: the panel keeps showing the filters of the
  // section that was open last, so the way back is one click.
  let lastSection = $state<'downloads' | 'torrents'>($route === 'torrents' ? 'torrents' : 'downloads');
  $effect(() => {
    if ($route === 'downloads' || $route === 'torrents') lastSection = $route;
  });
  const section = $derived(lastSection);
  const filter = $derived({ group: prefs.group, category: prefs.category, query: prefs.query });
  const groupCounts = $derived(countGroups(downloads.items, filter));
  const categoryCounts = $derived(countCategories(downloads.items, filter));
  const summary = $derived(summarize(downloads.items));
  const torrentSummary = $derived(summarizeTorrents(torrents.items));
  const torrentCounts = $derived(countTorrentGroups(torrents.items, torrents.query));

  /** Filters apply to the list, so choosing one from another page goes back to the list. */
  function showList(): void {
    if ($route !== 'downloads') location.hash = '#/';
    onclose();
  }

  function pickGroup(group: Group): void {
    prefs.setGroup(group);
    showList();
  }

  function pickTorrentGroup(group: TorrentGroup): void {
    torrents.setGroup(group);
    if ($route !== 'torrents') location.hash = '#/torrents';
    onclose();
  }

  function pickCategory(category: Category | 'all'): void {
    prefs.setCategory(category);
    showList();
  }
</script>

<aside
  id="sidebar"
  bind:this={el}
  {inert}
  class={[
    'scroller flex flex-col gap-4 overflow-y-auto border-r border-border bg-surface px-3.5 py-4',
    // Wide screens: a permanent panel next to the content.
    'lg:sticky lg:top-0 lg:h-dvh',
    // Narrow screens: a drawer. `visibility` flips after the slide-out so it is not cut short.
    'max-lg:fixed max-lg:inset-y-0 max-lg:left-0 max-lg:z-40 max-lg:w-[min(20rem,86vw)] max-lg:pt-[calc(1rem+env(safe-area-inset-top))] max-lg:pb-[calc(1rem+env(safe-area-inset-bottom))]',
    open
      ? 'max-lg:visible max-lg:translate-x-0 max-lg:shadow-2xl max-lg:[transition:transform_0.2s_ease,visibility_0s]'
      : 'max-lg:invisible max-lg:-translate-x-[105%] max-lg:[transition:transform_0.2s_ease,visibility_0s_linear_0.2s]',
  ]}
>
  <!-- Logo and section switch stay in view while the filters scroll. The negative offsets undo the
       panel's padding, which is larger in the drawer by the safe area. -->
  <div
    class="sticky -top-4 z-10 -mx-3.5 -mt-4 grid shrink-0 gap-4 border-b border-border bg-surface px-3.5 pt-4 pb-3 max-lg:top-[calc(-1rem-env(safe-area-inset-top))] max-lg:mt-[calc(-1rem-env(safe-area-inset-top))] max-lg:pt-[calc(1rem+env(safe-area-inset-top))]"
    data-part="sidebar-header"
  >
    <div class="flex items-center justify-between pr-1 pl-1.5">
      <span class="flex items-center gap-2.5 text-lg font-bold tracking-tight">
        <span
          class="relative grid size-8.5 place-items-center rounded-xl bg-accent text-accent-contrast shadow-[0_2px_12px_-2px_color-mix(in_oklab,var(--accent)_55%,transparent)]"
        >
          <Icon name="down" size={18} />
          {#if summary.active > 0 || torrentSummary.active > 0}
            <span
              class="absolute -top-0.5 -right-0.5 size-2.5 rounded-full bg-success ring-2 ring-surface"
              aria-hidden="true"
            ></span>
          {/if}
        </span>
        FetchBox
      </span>
      <button class="btn icon ghost lg:hidden" aria-label={t('nav.close')} onclick={onclose}>
        <Icon name="x" />
      </button>
    </div>

    <!-- The two sections come first: what the panel filters below depends on the choice. -->
    <nav aria-label={t('nav.sections')}>
      <ul class="grid grid-cols-2 gap-1 rounded-xl border border-border/70 bg-surface-2/80 p-1" data-part="sections">
        {#each SECTIONS as r (r.id)}
          <li>
            <a
              class="flex min-h-9 items-center justify-center gap-1.5 rounded-lg px-2 py-1.5 text-sm font-semibold text-muted no-underline transition-[background-color,color,box-shadow] duration-150 hover:text-text aria-[current=page]:bg-surface aria-[current=page]:text-accent aria-[current=page]:shadow-card"
              href={'#' + r.path}
              aria-current={$route === r.id ? 'page' : undefined}
              data-section={r.id}
              data-last={section === r.id ? '' : undefined}
              onclick={onclose}
            >
              <Icon name={NAV_ICONS[r.id]} size={17} />{t(`nav.${r.id}`)}
              {#if r.id === 'torrents' && torrentSummary.active > 0}
                <span class="rounded-full bg-accent-soft px-1.5 py-0.5 text-[0.68rem] font-semibold text-accent tabular-nums" data-part="torrent-count">{torrentSummary.active}</span>
              {/if}
            </a>
          </li>
        {/each}
      </ul>
    </nav>
  </div>

  {#if section === 'torrents'}
    <section aria-labelledby="filters-status" data-part="torrent-filters">
      <h2 id="filters-status" class={HEADING}>{t('filters.status')}</h2>
      <ul class="grid gap-0.5">
        {#each TORRENT_GROUPS as g (g)}
          <li>
            <button class={ITEM} aria-pressed={onTorrents && torrents.group === g} onclick={() => pickTorrentGroup(g)}>
              <span class={TORRENT_GROUP_COLOR[g]}><Icon name={TORRENT_GROUP_ICON[g]} size={18} /></span>
              {t(`torrentGroup.${g}`)}<span class={COUNT}>{torrentCounts[g]}</span>
            </button>
          </li>
        {/each}
      </ul>
    </section>
  {:else}
  <section aria-labelledby="filters-status">
    <h2 id="filters-status" class={HEADING}>{t('filters.status')}</h2>
    <ul class="grid gap-0.5">
      {#each GROUPS as g (g.id)}
        <li>
          <button class={ITEM} aria-pressed={onList && prefs.group === g.id} onclick={() => pickGroup(g.id)}>
            <span class={GROUP_COLOR[g.id]}><Icon name={GROUP_ICON[g.id]} size={18} /></span>
            {t(`group.${g.id}`)}<span class={COUNT}>{groupCounts[g.id]}</span>
          </button>
        </li>
      {/each}
    </ul>
  </section>

  <section aria-labelledby="filters-categories">
    <h2 id="filters-categories" class={HEADING}>{t('filters.categories')}</h2>
    <ul class="grid gap-0.5">
      <li>
        <button class={ITEM} aria-pressed={onList && prefs.category === 'all'} onclick={() => pickCategory('all')}>
          {t('downloads.filter.allCategories')}<span class={COUNT}>{categoryCounts.all}</span>
        </button>
      </li>
      {#each CATEGORIES as c (c)}
        <li>
          <button class={ITEM} aria-pressed={onList && prefs.category === c} onclick={() => pickCategory(c)}>
            <CategoryIcon category={c} size={18} />{t(`category.${c}`)}<span class={COUNT}>{categoryCounts[c]}</span>
          </button>
        </li>
      {/each}
    </ul>
  </section>
  {/if}

  <!-- Stays in view while the lists above scroll (short windows, phones). -->
  <div class="sticky -bottom-4 mt-auto -mb-4 -mx-3.5 grid gap-1.5 border-t border-border bg-surface px-3.5 pt-3 pb-4">
    {#if section === 'torrents' && torrentSummary.active > 0}
      <p
        class="flex items-center gap-3 rounded-xl border border-accent/20 bg-accent-soft px-3 py-2 text-xs font-semibold tabular-nums"
        title={t('app.totalSpeed')}
      >
        <span class="size-2 shrink-0 animate-pulse rounded-full bg-accent"></span>
        <span class="text-accent">↓ {i18n.speed(torrentSummary.down)}</span>
        <span class="text-success">↑ {i18n.speed(torrentSummary.up)}</span>
      </p>
    {:else if section === 'downloads' && summary.active > 0}
      <p
        class="flex items-center gap-2 rounded-xl border border-accent/20 bg-accent-soft px-3 py-2 text-xs font-semibold text-accent tabular-nums"
        title={t('app.totalSpeed')}
      >
        <span class="size-2 shrink-0 animate-pulse rounded-full bg-accent"></span>
        ↓ {i18n.speed(summary.speed)}
      </p>
    {/if}
    <nav aria-label={t('nav.main')}>
      <ul class="grid gap-0.5">
        {#each pageRoutes as r (r.id)}
          <li>
            <a
              class={ITEM}
              href={'#' + r.path}
              aria-current={$route === r.id ? 'page' : undefined}
              onclick={onclose}
            >
              <Icon name={NAV_ICONS[r.id]} size={20} />{t(`nav.${r.id}`)}
              {#if r.id === 'extensions' && attention > 0}
                <span class="ml-auto size-2 rounded-full bg-warning" data-part="extensions-attention" role="img" aria-label={t('nav.extensions.attention', { n: attention })}></span>
              {/if}
            </a>
          </li>
        {/each}
      </ul>
    </nav>
    <button
      class={ITEM}
      onclick={() => theme.cycle()}
      aria-label={t('theme.button', { theme: t(`theme.${theme.pref}`) })}
    >
      <Icon name={THEME_ICONS[theme.pref]} size={20} />{t(`theme.${theme.pref}`)}
    </button>
    <DiskRing />
  </div>
</aside>
