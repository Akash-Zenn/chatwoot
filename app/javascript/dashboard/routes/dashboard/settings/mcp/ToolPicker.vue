<script setup>
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import Checkbox from 'dashboard/components-next/checkbox/Checkbox.vue';

const props = defineProps({
  tools: {
    type: Array,
    required: true,
  },
});

// The names of the chosen tools.
const selected = defineModel({ type: Array, required: true });

const { t, te } = useI18n();

const groups = computed(() =>
  [
    {
      key: 'READ',
      tools: props.tools.filter(tool => tool.read_only),
      badgeClass: 'bg-n-slate-3 text-n-slate-11',
    },
    {
      key: 'WRITE',
      tools: props.tools.filter(tool => !tool.read_only),
      badgeClass: 'bg-n-amber-3 text-n-amber-11',
    },
  ].filter(group => group.tools.length)
);

// A short description for admins; the server's description is written for the assistant.
const descriptionOf = tool => {
  const key = `MCP_TOKENS.TOOL_DESCRIPTIONS.${tool.name.toUpperCase()}`;
  return te(key) ? t(key) : tool.description;
};

const isSelected = tool => selected.value.includes(tool.name);

const selectedCount = group => group.tools.filter(isSelected).length;

const allSelected = group => selectedCount(group) === group.tools.length;

const someSelected = group => selectedCount(group) > 0 && !allSelected(group);

const toggleTool = (tool, checked) => {
  selected.value = checked
    ? [...selected.value, tool.name]
    : selected.value.filter(name => name !== tool.name);
};

const allTools = computed(() => ({ tools: props.tools }));

const toggleGroup = (group, checked) => {
  const names = group.tools.map(tool => tool.name);
  const others = selected.value.filter(name => !names.includes(name));
  selected.value = checked ? [...others, ...names] : others;
};
</script>

<template>
  <div class="flex flex-col gap-3">
    <label
      class="flex items-center gap-3 px-4 py-2.5 border cursor-pointer rounded-xl border-n-weak bg-n-alpha-1"
    >
      <Checkbox
        :model-value="allSelected(allTools)"
        :indeterminate="someSelected(allTools)"
        @update:model-value="checked => toggleGroup(allTools, checked)"
      />
      <span class="flex-1 text-sm font-medium text-n-slate-12">
        {{ $t('MCP_TOKENS.CREATE.SELECT_ALL_TOOLS') }}
      </span>
      <span class="text-xs text-n-slate-11 whitespace-nowrap">
        {{
          $t('MCP_TOKENS.CREATE.SELECTED_COUNT', {
            selected: selectedCount(allTools),
            total: tools.length,
          })
        }}
      </span>
    </label>
    <div class="flex flex-col gap-3 overflow-y-auto max-h-[20rem] pe-1">
      <section
        v-for="group in groups"
        :key="group.key"
        class="flex-shrink-0 overflow-hidden border rounded-xl border-n-weak"
      >
        <div
          class="flex items-start gap-3 px-4 py-3 border-b bg-n-alpha-1 border-n-weak"
        >
          <span class="flex flex-col flex-1 min-w-0 gap-0.5">
            <span class="flex flex-wrap items-center gap-2">
              <span class="text-sm font-medium text-n-slate-12">
                {{ $t(`MCP_TOKENS.CREATE.GROUPS.${group.key}.TITLE`) }}
              </span>
              <span
                class="px-1.5 py-0.5 text-xs rounded"
                :class="group.badgeClass"
              >
                {{ $t(`MCP_TOKENS.CREATE.GROUPS.${group.key}.BADGE`) }}
              </span>
              <span class="text-xs text-n-slate-11">
                {{
                  $t('MCP_TOKENS.CREATE.SELECTED_COUNT', {
                    selected: selectedCount(group),
                    total: group.tools.length,
                  })
                }}
              </span>
            </span>
            <span class="text-xs text-n-slate-11">
              {{ $t(`MCP_TOKENS.CREATE.GROUPS.${group.key}.DESCRIPTION`) }}
            </span>
          </span>
          <label
            class="flex items-center flex-shrink-0 gap-2 px-2.5 py-1 border rounded-lg cursor-pointer border-n-weak bg-n-solid-1 hover:bg-n-alpha-2"
          >
            <Checkbox
              :model-value="allSelected(group)"
              :indeterminate="someSelected(group)"
              @update:model-value="checked => toggleGroup(group, checked)"
            />
            <span class="text-xs font-medium text-n-slate-12 whitespace-nowrap">
              {{ $t('MCP_TOKENS.CREATE.SELECT_ALL') }}
            </span>
          </label>
        </div>
        <div class="divide-y divide-n-weak">
          <label
            v-for="tool in group.tools"
            :key="tool.name"
            class="flex items-start gap-3 px-4 py-2.5 cursor-pointer hover:bg-n-alpha-1"
          >
            <Checkbox
              class="mt-0.5"
              :model-value="isSelected(tool)"
              @update:model-value="checked => toggleTool(tool, checked)"
            />
            <span class="flex flex-col min-w-0 gap-0.5">
              <span class="flex flex-wrap items-center gap-2">
                <span class="text-sm text-n-slate-12">{{ tool.title }}</span>
                <span
                  v-if="tool.reaches_customers"
                  class="px-1.5 py-0.5 text-xs rounded bg-n-ruby-3 text-n-ruby-11"
                >
                  {{ $t('MCP_TOKENS.CREATE.REACHES_CUSTOMERS') }}
                </span>
              </span>
              <span class="text-xs text-n-slate-11">
                {{ descriptionOf(tool) }}
              </span>
            </span>
          </label>
        </div>
      </section>
    </div>
  </div>
</template>
