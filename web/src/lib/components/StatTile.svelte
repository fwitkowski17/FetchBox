<script lang="ts">
  // One number with its label and, if there is something to add, a line under it.
  import type { Snippet } from 'svelte';

  interface Props {
    label: string;
    /** The figure, already formatted. */
    value: string;
    /** A smaller line under it. */
    note?: string | undefined;
    /** What `value` is, for a screen reader, when the text alone is not enough. */
    title?: string | undefined;
    children?: Snippet;
  }

  let { label, value, note, title, children }: Props = $props();
</script>

<div
  class="grid content-start gap-1.5 rounded-2xl border border-border bg-surface p-4 shadow-card transition-[border-color,box-shadow] duration-150 hover:border-[color-mix(in_oklab,var(--border)_55%,var(--muted))] hover:shadow-card-hover"
  data-part="stat"
>
  <p class="text-xs font-semibold tracking-wide text-muted uppercase">{label}</p>
  <p class="truncate text-2xl font-bold tracking-tight tabular-nums" {title} data-part="stat-value">{value}</p>
  {#if note}<p class="line-clamp-2 text-xs break-words text-muted" title={note}>{note}</p>{/if}
  {@render children?.()}
</div>
