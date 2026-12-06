<script lang="ts">
  import { untrack } from 'svelte';
  import { fly } from 'svelte/transition';
  import CategoryIcon from '../lib/components/CategoryIcon.svelte';
  import DownloadCard from '../lib/components/DownloadCard.svelte';
  import DownloadTable from '../lib/components/DownloadTable.svelte';
  import SelectionBar from '../lib/components/SelectionBar.svelte';
  import Icon from '../lib/components/Icon.svelte';
  import { i18n, t } from '../lib/i18n';
  import { addDialog } from '../lib/stores/addDialog.svelte';
  import { disk } from '../lib/stores/disk.svelte';
  import { downloads } from '../lib/stores/downloads.svelte';
  import { selection } from '../lib/stores/selection.svelte';
  import { prefs } from '../lib/stores/prefs.svelte';
  import { toast } from '../lib/stores/toast.svelte';
  import { diskView } from '../lib/util/disk';
  import { formatPercent } from '../lib/util/format';
  import { GROUP_COLOR, GROUP_ICON } from '../lib/util/groupStyle';
  import { motion } from '../lib/util/motion';
  import {
    SORT_OPTIONS,
    filterDownloads,
    sortDownloads,
    summarize,
    VIEW_MODES,
    type SortKey,
  } from '../lib/util/downloads';

  const filter = $derived({ group: prefs.group, category: prefs.category, query: prefs.query });
  const visible = $derived(
    sortDownloads(filterDownloads(downloads.items, filter), prefs.sort, i18n.locale),
  );
  const summary = $derived(summarize(downloads.items));
  const completedCount = $derived(downloads.items.filter((d) => d.status === 'completed').length);
  const diskInfo = $derived(disk.value);
  const diskState = $derived(diskInfo ? diskView(diskInfo) : null);
  const finished = $derived(
    downloads.items.filter((d) => d.status === 'completed' || d.status === 'failed' || d.status === 'cancelled').length,
  );
  const filtering = $derived(prefs.group !== 'all' || prefs.category !== 'all' || prefs.query.trim() !== '');

  /** Only what is on screen can be selected: a filter that hides a download deselects it. */
  $effect(() => {
    const shown = new Set(visible.map((d) => d.id));
    untrack(() => selection.keepOnly(shown));
  });
  // Leaving the page ends the selection mode.
  $effect(() => () => selection.exit());

  const archivedCount = $derived(downloads.items.filter((d) => d.archived).length);

  const sortLabel = $derived(t(`sort.${prefs.sort.dir}`));

  async function clearFinished(): Promise<void> {
    const n = finished;
    await downloads.clearFinished();
    toast.success(t('downloads.cleared', { n }));
  }

  function resetFilters(): void {
    prefs.setGroup('all');
    prefs.setCategory('all');
    prefs.query = '';
  }
</script>

<header class="mb-5 flex flex-wrap items-end justify-between gap-x-4 gap-y-3">
  <div>
    <h1 class="text-2xl font-bold tracking-tight sm:text-[1.75rem]">{t('downloads.title')}</h1>
    <p class="mt-1 text-sm text-muted tabular-nums" aria-live="off" data-part="summary">
      {#if summary.active > 0}
        <span class="inline-flex items-center gap-1 font-semibold text-accent">
          <Icon name="down" size={15} />{i18n.speed(summary.speed)}
        </span>
        · {t('downloads.summary.active', { n: summary.active })}{summary.queued > 0
          ? ` · ${t('downloads.summary.queued', { n: summary.queued })}`
          : ''}
      {:else if summary.queued > 0}
        {t('downloads.summary.queued', { n: summary.queued })}
      {:else}
        {t('downloads.summary.idle')}
      {/if}
    </p>
  </div>
  <div class="flex flex-wrap items-center gap-2">
    {#if downloads.items.length > 0 && !selection.active}
      <button class="btn whitespace-nowrap" onclick={() => selection.enter()} data-part="select-mode">
        <Icon name="select" size={17} />{t('downloads.select')}
      </button>
    {/if}
    {#if finished > 0 && !selection.active}
      <button class="btn whitespace-nowrap" onclick={clearFinished}>
        <Icon name="trash" size={17} />{t('downloads.clearFinished', { n: finished })}
      </button>
    {/if}
    <!-- With an empty list the big button below does this; on narrow screens the floating one. -->
    {#if downloads.items.length > 0 && !selection.active}
      <button
        class="btn primary whitespace-nowrap max-lg:hidden"
        data-part="add"
        onclick={() => addDialog.show()}
      >
        <Icon name="plus" size={18} />{t('downloads.add')}
      </button>
    {/if}
  </div>
</header>

{#if downloads.items.length > 0}
  <section
    class="mb-4 grid grid-cols-2 gap-3 lg:grid-cols-4"
    aria-label={t('downloads.title')}
    data-part="overview"
  >
    <div
      class={[
        'grid content-between gap-2 rounded-2xl border bg-surface px-4 py-3.5 shadow-card transition-colors',
        summary.active > 0 ? 'border-[var(--accent-border)]' : 'border-border',
      ]}
    >
      <div class="flex items-center justify-between gap-2">
        <span class="text-xs font-semibold tracking-wide text-muted uppercase">{t('sort.speed')}</span>
        <span
          class={[
            'grid size-7 place-items-center rounded-lg',
            summary.active > 0 ? 'bg-accent-soft text-accent' : 'bg-surface-2 text-muted',
          ]}
        >
          <Icon name="down" size={15} />
        </span>
      </div>
      <p class={['truncate text-xl font-bold tracking-tight tabular-nums', summary.active > 0 ? 'text-accent' : 'text-text']}>
        {summary.active > 0 ? i18n.speed(summary.speed) : '—'}
      </p>
    </div>

    <button
      type="button"
      class={[
        'grid content-between gap-2 rounded-2xl border bg-surface px-4 py-3.5 text-left shadow-card transition-[border-color,box-shadow,background-color] duration-150 hover:shadow-card-hover',
        prefs.group === 'active'
          ? 'border-accent bg-accent-soft'
          : 'border-border hover:border-[color-mix(in_oklab,var(--border)_55%,var(--muted))]',
      ]}
      onclick={() => prefs.setGroup(prefs.group === 'active' ? 'all' : 'active')}
    >
      <div class="flex items-center justify-between gap-2">
        <span class="text-xs font-semibold tracking-wide text-muted uppercase">{t('group.active')}</span>
        <span class="grid size-7 place-items-center rounded-lg bg-accent-soft text-accent">
          <Icon name="play" size={14} />
        </span>
      </div>
      <div class="flex items-baseline gap-2 tabular-nums">
        <span class="text-xl font-bold tracking-tight text-text">{summary.active}</span>
        {#if summary.queued > 0}
          <span class="truncate text-xs font-medium text-muted">
            {t('downloads.summary.queued', { n: summary.queued })}
          </span>
        {/if}
      </div>
    </button>

    <button
      type="button"
      class={[
        'grid content-between gap-2 rounded-2xl border bg-surface px-4 py-3.5 text-left shadow-card transition-[border-color,box-shadow,background-color] duration-150 hover:shadow-card-hover',
        prefs.group === 'completed'
          ? 'border-accent bg-accent-soft'
          : 'border-border hover:border-[color-mix(in_oklab,var(--border)_55%,var(--muted))]',
      ]}
      onclick={() => prefs.setGroup(prefs.group === 'completed' ? 'all' : 'completed')}
    >
      <div class="flex items-center justify-between gap-2">
        <span class="text-xs font-semibold tracking-wide text-muted uppercase">{t('group.completed')}</span>
        <span class="grid size-7 place-items-center rounded-lg bg-success-soft text-success">
          <Icon name="check" size={15} />
        </span>
      </div>
      <p class="text-xl font-bold tracking-tight text-text tabular-nums">{completedCount}</p>
    </button>

    {#if diskInfo && diskState}
      <div class="grid content-between gap-2 rounded-2xl border border-border bg-surface px-4 py-3.5 shadow-card">
        <div class="flex items-center justify-between gap-2">
          <span class="truncate text-xs font-semibold tracking-wide text-muted uppercase">
            {t('disk.of', { size: i18n.bytes(diskInfo.total) })}
          </span>
          <span
            class={[
              'text-xs font-semibold tabular-nums',
              diskState.level === 'full'
                ? 'text-danger'
                : diskState.level === 'warn'
                  ? 'text-warning'
                  : 'text-muted',
            ]}
          >
            {formatPercent(diskState.used)}
          </span>
        </div>
        <div class="grid gap-1.5">
          <p class="truncate text-lg font-bold tracking-tight text-text tabular-nums">
            {t('disk.free', { size: i18n.bytes(diskInfo.available) })}
          </p>
          <div class="h-1.5 overflow-hidden rounded-full bg-surface-2" aria-hidden="true">
            <div
              class={[
                'h-full rounded-full transition-[width] duration-500 ease-out',
                diskState.level === 'full'
                  ? 'bg-danger'
                  : diskState.level === 'warn'
                    ? 'bg-warning'
                    : 'bg-accent',
              ]}
              style:width="{Math.min(100, Math.round(diskState.used * 100))}%"
            ></div>
          </div>
        </div>
      </div>
    {/if}
  </section>
{/if}

<div class="mb-4 grid gap-2 rounded-2xl border border-border bg-surface p-2 shadow-card sm:grid-cols-[minmax(0,1fr)_auto]">
  <div class="relative">
    <span class="pointer-events-none absolute top-1/2 left-3.5 -translate-y-1/2 text-muted">
      <Icon name="search" size={18} />
    </span>
    <label class="sr-only" for="q">{t('downloads.search.label')}</label>
    <input
      id="q"
      class="input border-transparent bg-surface-2/65 pl-10 focus-visible:bg-surface"
      type="search"
      placeholder={t('downloads.search.placeholder')}
      autocomplete="off"
      bind:value={prefs.query}
    />
  </div>

  <div class="flex gap-2">
    <label class="sr-only" for="sort">{t('downloads.sort.label')}</label>
    <select
      id="sort"
      class="select min-w-36 flex-1 bg-surface-2/65 border-transparent focus-visible:bg-surface"
      value={prefs.sort.key}
      onchange={(e) => prefs.setSortKey(e.currentTarget.value as SortKey)}
    >
      {#each SORT_OPTIONS as o (o.key)}
        <option value={o.key}>{t(`sort.${o.key}`)}</option>
      {/each}
    </select>
    <button
      class="btn icon border-transparent bg-surface-2/65"
      onclick={() => prefs.toggleSortDir()}
      aria-label={t('downloads.sort.direction', { direction: sortLabel })}
      title={sortLabel}
    >
      <Icon name={prefs.sort.dir === 'asc' ? 'up' : 'down'} />
    </button>
    <div
      class="inline-flex h-11 shrink-0 rounded-xl bg-surface-2/80 p-1"
      role="group"
      aria-label={t('downloads.view.label')}
      data-part="view"
    >
      {#each VIEW_MODES as mode (mode)}
        <button
          type="button"
          class={[
            'grid h-full w-10 place-items-center rounded-lg transition-[background-color,color,box-shadow] duration-150',
            prefs.view === mode ? 'bg-surface text-accent shadow-card' : 'text-muted hover:text-text',
          ]}
          aria-pressed={prefs.view === mode}
          aria-label={t(`downloads.view.${mode}`)}
          title={t(`downloads.view.${mode}`)}
          onclick={() => prefs.setView(mode)}
          data-view={mode}
        >
          <Icon name={mode === 'cards' ? 'viewCards' : 'viewTable'} size={18} />
        </button>
      {/each}
    </div>
  </div>
</div>

<!-- The side panel shows the filters on wide screens; on narrow ones they sit in the menu, so
     the ones in effect are listed here and can be removed with one tap. -->
{#if prefs.group !== 'all' || prefs.category !== 'all'}
  <div class="mb-3 flex flex-wrap gap-1.5 lg:hidden" role="group" aria-label={t('filters.active')}>
    {#each [prefs.group !== 'all' ? { name: t(`group.${prefs.group}`), group: prefs.group, clear: () => prefs.setGroup('all') } : null, prefs.category !== 'all' ? { name: t(`category.${prefs.category}`), category: prefs.category, clear: () => prefs.setCategory('all') } : null] as tag (tag?.name)}
      {#if tag}
        <button
          class="inline-flex min-h-9 items-center gap-1.5 rounded-full border border-accent bg-accent-soft py-0.5 pr-2.5 pl-3.5 text-sm font-semibold text-accent"
          aria-label={t('filters.remove', { name: tag.name })}
          onclick={tag.clear}
        >
          {#if tag.group}
            <span class={GROUP_COLOR[tag.group]}><Icon name={GROUP_ICON[tag.group]} size={16} /></span>
          {:else if tag.category}
            <CategoryIcon category={tag.category} size={16} />
          {/if}
          {tag.name}<Icon name="x" size={14} />
        </button>
      {/if}
    {/each}
  </div>
{/if}

{#if !downloads.loaded && !downloads.loadError}
  <p class="mt-10 text-center text-muted" role="status">{t('common.loading')}</p>
{:else if downloads.loadError && !downloads.loaded}
  <div class="mt-10 grid justify-items-center gap-3 text-center text-muted" role="alert">
    <p>{t('downloads.loadFailed', { error: i18n.errorText(downloads.loadError) })}</p>
    <button class="btn" onclick={() => downloads.reload()}>{t('common.tryAgain')}</button>
  </div>
{:else if downloads.items.length === 0}
  <div class="mt-8 grid justify-items-center gap-4 rounded-2xl border border-dashed border-border bg-surface/65 px-6 py-14 text-center text-muted">
    <span class="grid size-16 place-items-center rounded-2xl bg-accent-soft text-accent ring-1 ring-inset ring-accent/20">
      <Icon name="down" size={28} />
    </span>
    <p class="text-base font-medium text-text">{t('downloads.empty')}</p>
    <button class="btn primary" onclick={() => addDialog.show()}>
      <Icon name="plus" size={18} />{t('downloads.empty.add')}
    </button>
  </div>
{:else if visible.length === 0}
  <div class="mt-8 grid justify-items-center gap-3 rounded-2xl border border-dashed border-border bg-surface/65 px-6 py-12 text-center text-muted">
    {#if prefs.group === 'all' && archivedCount > 0 && prefs.category === 'all' && prefs.query.trim() === ''}
      <p>{t('downloads.allArchived')}</p>
      <button class="btn" onclick={() => prefs.setGroup('archived')}>{t('downloads.showArchived')}</button>
    {:else}
      <p>{t('downloads.noMatch')}</p>
      {#if filtering}<button class="btn" onclick={resetFilters}>{t('downloads.clearFilters')}</button>{/if}
    {/if}
  </div>
{:else}
  {#if prefs.view === 'table'}
    <div class="mt-4"><DownloadTable items={visible} /></div>
  {:else}
    <ul class="mt-4 grid grid-cols-[repeat(auto-fill,minmax(min(100%,25rem),1fr))] gap-3">
      {#each visible as d (d.id)}
        <li in:fly={{ y: 10, duration: motion(220) }}><DownloadCard download={d} /></li>
      {/each}
    </ul>
  {/if}
{/if}

{#if selection.active}
  <SelectionBar {visible} />
  <!-- Room for the bar, so the last card is not hidden behind it. -->
  <div class="h-20" aria-hidden="true"></div>
{/if}
