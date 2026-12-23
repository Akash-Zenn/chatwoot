<script setup>
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import { BaseTableRow, BaseTableCell } from 'dashboard/components-next/table';
import Button from 'dashboard/components-next/button/Button.vue';
import { dateFormat, dynamicTime } from 'shared/helpers/timeHelper';

const props = defineProps({
  mcpToken: {
    type: Object,
    required: true,
  },
});

const emit = defineEmits(['edit', 'revoke']);
const { t } = useI18n();

const STATUS_CLASSES = {
  active: 'bg-n-teal-3 text-n-teal-11',
  expired: 'bg-n-amber-3 text-n-amber-11',
  revoked: 'bg-n-slate-3 text-n-slate-11',
};

const statusLabel = computed(() =>
  t(`MCP_TOKENS.STATUS.${props.mcpToken.status.toUpperCase()}`)
);

const expiresLabel = computed(() =>
  props.mcpToken.expires_at
    ? dateFormat(props.mcpToken.expires_at)
    : t('MCP_TOKENS.NEVER')
);

const lastUsedLabel = computed(() =>
  props.mcpToken.last_used_at
    ? dynamicTime(props.mcpToken.last_used_at)
    : t('MCP_TOKENS.NOT_USED')
);
</script>

<template>
  <BaseTableRow :item="mcpToken">
    <template #default>
      <BaseTableCell>
        <div class="font-medium text-n-slate-12 break-words">
          {{ mcpToken.name }}
        </div>
        <div class="text-sm text-n-slate-11 font-mono">
          {{ `${mcpToken.token_hint}…` }}
        </div>
      </BaseTableCell>
      <BaseTableCell>
        <span class="text-sm text-n-slate-12">{{ mcpToken.user.name }}</span>
      </BaseTableCell>
      <BaseTableCell>
        <span
          v-tooltip.top="mcpToken.tools.join(', ')"
          class="text-sm text-n-slate-12"
        >
          {{ $t('MCP_TOKENS.TOOLS_COUNT', mcpToken.tools.length) }}
        </span>
      </BaseTableCell>
      <BaseTableCell>
        <span class="text-sm text-n-slate-12">{{ expiresLabel }}</span>
      </BaseTableCell>
      <BaseTableCell>
        <span class="text-sm text-n-slate-11">{{ lastUsedLabel }}</span>
      </BaseTableCell>
      <BaseTableCell>
        <span
          class="px-2 py-0.5 text-xs font-medium rounded-md"
          :class="STATUS_CLASSES[mcpToken.status]"
        >
          {{ statusLabel }}
        </span>
      </BaseTableCell>
      <BaseTableCell align="end" class="w-24">
        <div class="flex items-center justify-end gap-1">
          <Button
            v-if="mcpToken.status !== 'revoked'"
            v-tooltip.top="$t('MCP_TOKENS.EDIT.BUTTON')"
            icon="i-lucide-pencil"
            slate
            sm
            @click="emit('edit', mcpToken)"
          />
          <Button
            v-if="mcpToken.status === 'active'"
            v-tooltip.top="$t('MCP_TOKENS.REVOKE.BUTTON')"
            icon="i-lucide-ban"
            slate
            sm
            class="hover:enabled:text-n-ruby-11 hover:enabled:bg-n-ruby-2"
            @click="emit('revoke', mcpToken)"
          />
        </div>
      </BaseTableCell>
    </template>
  </BaseTableRow>
</template>
