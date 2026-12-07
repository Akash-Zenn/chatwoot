<script setup>
import { computed, ref, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import { useMapGetter, useStore } from 'dashboard/composables/store';
import { useAlert } from 'dashboard/composables';
import NextButton from 'dashboard/components-next/button/Button.vue';
import DropdownMenu from 'dashboard/components-next/dropdown-menu/DropdownMenu.vue';

const props = defineProps({
  chat: {
    type: Object,
    required: true,
  },
});

// The list conversation attribute the inbox's Agent Bot reads to decide how it takes part.
const AI_MODE_ATTRIBUTE_KEY = 'ai_mode';

const { t } = useI18n();
const store = useStore();
const getAgentBotIdForInbox = useMapGetter('agentBots/getAgentBotIdForInbox');
const getAttributesByModel = useMapGetter('attributes/getAttributesByModel');
const isMenuOpen = ref(false);
const isUpdating = ref(false);

const inboxId = computed(() => props.chat.inbox_id);

watch(
  inboxId,
  id => {
    if (id && getAgentBotIdForInbox.value(id) === undefined) {
      store.dispatch('agentBots/fetchAgentBotInbox', id);
    }
  },
  { immediate: true }
);

const modes = computed(() => {
  const definition = getAttributesByModel
    .value('conversation_attribute')
    .find(attribute => attribute.attribute_key === AI_MODE_ATTRIBUTE_KEY);
  return definition?.attribute_values || [];
});

const currentMode = computed(
  () => props.chat.custom_attributes?.[AI_MODE_ATTRIBUTE_KEY]
);

const showMenuButton = computed(
  () =>
    Boolean(getAgentBotIdForInbox.value(inboxId.value)) &&
    modes.value.length > 0
);

const menuItems = computed(() =>
  modes.value.map(mode => ({
    label: mode,
    value: mode,
    action: 'set_ai_mode',
    isSelected: mode === currentMode.value,
  }))
);

const setMode = async ({ value }) => {
  isMenuOpen.value = false;
  if (value === currentMode.value) return;

  isUpdating.value = true;
  try {
    await store.dispatch('updateCustomAttributes', {
      conversationId: props.chat.id,
      customAttributes: {
        ...props.chat.custom_attributes,
        [AI_MODE_ATTRIBUTE_KEY]: value,
      },
    });
    useAlert(t('CONVERSATION.AI_MODE.SUCCESS', { mode: value }));
  } catch {
    useAlert(t('CONVERSATION.AI_MODE.ERROR'));
  } finally {
    isUpdating.value = false;
  }
};
</script>

<template>
  <div
    v-if="showMenuButton"
    v-on-clickaway="() => (isMenuOpen = false)"
    class="relative flex items-center"
  >
    <NextButton
      v-tooltip.bottom="t('CONVERSATION.AI_MODE.TOOLTIP')"
      :label="currentMode || t('CONVERSATION.AI_MODE.LABEL')"
      icon="i-lucide-bot"
      size="sm"
      color="slate"
      variant="faded"
      :is-loading="isUpdating"
      @click="isMenuOpen = !isMenuOpen"
    />
    <DropdownMenu
      v-if="isMenuOpen"
      :menu-items="menuItems"
      class="mt-1 ltr:right-0 rtl:left-0 top-full"
      @action="setMode"
    />
  </div>
  <template v-else />
</template>
