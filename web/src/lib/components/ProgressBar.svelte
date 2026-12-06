<script lang="ts">
  import type { Status } from '../api/types';

  interface Props {
    /** 0..1, or `null` when the total size is unknown. */
    value: number | null;
    status: Status;
    label: string;
  }

  let { value, status, label }: Props = $props();

  const FILL: Record<Status, string> = {
    queued: 'var(--muted)',
    downloading: 'var(--accent)',
    paused: 'var(--warning)',
    verifying: 'var(--accent)',
    completed: 'var(--success)',
    failed: 'var(--danger)',
    cancelled: 'var(--danger)',
  };

  const indeterminate = $derived(value === null && status === 'downloading');
  const percent = $derived(value === null ? 0 : Math.round(value * 1000) / 10);
</script>

<progress
  class="fb-progress"
  aria-label={label}
  max={100}
  value={indeterminate ? undefined : percent}
  style:--progress-bar-fill={FILL[status]}
></progress>
