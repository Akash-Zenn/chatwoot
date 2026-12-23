<script setup>
import { computed, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import { useAlert } from 'dashboard/composables';
import { useMapGetter } from 'dashboard/composables/store';
import { copyTextToClipboard } from 'shared/helpers/clipboard';
import Dialog from 'dashboard/components-next/dialog/Dialog.vue';
import Input from 'dashboard/components-next/input/Input.vue';
import Select from 'dashboard/components-next/select/Select.vue';
import Checkbox from 'dashboard/components-next/checkbox/Checkbox.vue';
import Button from 'dashboard/components-next/button/Button.vue';
import McpTokensAPI from 'dashboard/api/mcpTokens';
import { EXPIRY_CHOICES, expiresAtFor } from './expiry';

const props = defineProps({
  tools: {
    type: Array,
    required: true,
  },
  serverUrl: {
    type: String,
    required: true,
  },
});

const emit = defineEmits(['created']);
const { t } = useI18n();
const agents = useMapGetter('agents/getAgents');

const dialogRef = ref(null);
const name = ref('');
const userId = ref('');
const selectedTools = ref([]);
const expiryChoice = ref(EXPIRY_CHOICES.DAYS_30);
const customDate = ref('');
const isSubmitting = ref(false);
const createdToken = ref('');

const agentOptions = computed(() =>
  agents.value.map(agent => ({
    value: agent.id,
    label: agent.available_name || agent.name,
  }))
);

const expiryOptions = computed(() =>
  Object.entries(EXPIRY_CHOICES).map(([key, value]) => ({
    value,
    label: t(`MCP_TOKENS.CREATE.EXPIRY_OPTIONS.${key}`),
  }))
);

const expiresAt = computed(() =>
  expiresAtFor(expiryChoice.value, customDate.value)
);

const canSubmit = computed(
  () =>
    name.value.trim() &&
    userId.value &&
    selectedTools.value.length &&
    expiresAt.value !== undefined
);

const isToolSelected = toolName => selectedTools.value.includes(toolName);

const toggleTool = (toolName, checked) => {
  selectedTools.value = checked
    ? [...selectedTools.value, toolName]
    : selectedTools.value.filter(selected => selected !== toolName);
};

const reset = () => {
  name.value = '';
  userId.value = '';
  selectedTools.value = props.tools.map(tool => tool.name);
  expiryChoice.value = EXPIRY_CHOICES.DAYS_30;
  customDate.value = '';
  createdToken.value = '';
};

const open = () => {
  reset();
  dialogRef.value.open();
};

const close = () => {
  dialogRef.value.close();
};

const submit = async () => {
  if (createdToken.value) {
    close();
    return;
  }
  if (!canSubmit.value) return;

  isSubmitting.value = true;
  try {
    const { data } = await McpTokensAPI.create({
      name: name.value.trim(),
      user_id: userId.value,
      tools: selectedTools.value,
      expires_at: expiresAt.value,
    });
    createdToken.value = data.token;
    emit('created');
  } catch (error) {
    useAlert(error.response?.data?.message || t('MCP_TOKENS.CREATE.ERROR'));
  } finally {
    isSubmitting.value = false;
  }
};

const copy = async value => {
  await copyTextToClipboard(value);
  useAlert(t('MCP_TOKENS.COPIED'));
};

defineExpose({ open });
</script>

<template>
  <Dialog
    ref="dialogRef"
    width="xl"
    overflow-y-auto
    :title="
      createdToken
        ? $t('MCP_TOKENS.CREATED.TITLE')
        : $t('MCP_TOKENS.CREATE.TITLE')
    "
    :description="
      createdToken
        ? $t('MCP_TOKENS.CREATED.DESCRIPTION')
        : $t('MCP_TOKENS.CREATE.DESCRIPTION')
    "
    :confirm-button-label="
      createdToken
        ? $t('MCP_TOKENS.CREATED.DONE')
        : $t('MCP_TOKENS.CREATE.SUBMIT')
    "
    :show-cancel-button="!createdToken"
    :disable-confirm-button="!createdToken && !canSubmit"
    :is-loading="isSubmitting"
    @confirm="submit"
  >
    <div v-if="createdToken" class="flex flex-col gap-4">
      <div class="flex flex-col gap-1">
        <span class="text-sm font-medium text-n-slate-12">
          {{ $t('MCP_TOKENS.SERVER_URL') }}
        </span>
        <div class="flex items-center gap-2">
          <code
            class="flex-1 px-3 py-2 text-sm rounded-lg bg-n-slate-3 text-n-slate-12 break-all"
          >
            {{ serverUrl }}
          </code>
          <Button
            v-tooltip.top="$t('MCP_TOKENS.COPY')"
            icon="i-lucide-copy"
            slate
            faded
            type="button"
            @click="copy(serverUrl)"
          />
        </div>
      </div>
      <div class="flex flex-col gap-1">
        <span class="text-sm font-medium text-n-slate-12">
          {{ $t('MCP_TOKENS.CREATED.TOKEN') }}
        </span>
        <div class="flex items-center gap-2">
          <code
            class="flex-1 px-3 py-2 text-sm rounded-lg bg-n-slate-3 text-n-slate-12 break-all"
          >
            {{ createdToken }}
          </code>
          <Button
            v-tooltip.top="$t('MCP_TOKENS.COPY')"
            icon="i-lucide-copy"
            slate
            faded
            type="button"
            @click="copy(createdToken)"
          />
        </div>
      </div>
    </div>

    <div v-else class="flex flex-col gap-4">
      <Input
        v-model="name"
        :label="$t('MCP_TOKENS.CREATE.NAME')"
        :placeholder="$t('MCP_TOKENS.CREATE.NAME_PLACEHOLDER')"
        autofocus
      />

      <div class="flex flex-col gap-1">
        <span class="text-sm font-medium text-n-slate-12">
          {{ $t('MCP_TOKENS.CREATE.ACTS_AS') }}
        </span>
        <Select
          v-model="userId"
          :options="agentOptions"
          :placeholder="$t('MCP_TOKENS.CREATE.ACTS_AS_PLACEHOLDER')"
        />
      </div>

      <div class="flex flex-col gap-2">
        <span class="text-sm font-medium text-n-slate-12">
          {{ $t('MCP_TOKENS.CREATE.TOOLS') }}
        </span>
        <label
          v-for="tool in tools"
          :key="tool.name"
          class="flex items-start gap-3 cursor-pointer"
        >
          <Checkbox
            class="mt-0.5"
            :model-value="isToolSelected(tool.name)"
            @update:model-value="checked => toggleTool(tool.name, checked)"
          />
          <span class="flex flex-col gap-0.5">
            <span class="text-sm text-n-slate-12">
              {{ tool.title }}
              <span
                v-if="tool.read_only"
                class="ms-1 px-1.5 py-0.5 text-xs rounded bg-n-slate-3 text-n-slate-11"
              >
                {{ $t('MCP_TOKENS.CREATE.READ_ONLY') }}
              </span>
            </span>
            <span
              v-tooltip.top="tool.description"
              class="text-xs text-n-slate-11 line-clamp-2"
            >
              {{ tool.description }}
            </span>
          </span>
        </label>
      </div>

      <div class="flex flex-col gap-1">
        <span class="text-sm font-medium text-n-slate-12">
          {{ $t('MCP_TOKENS.CREATE.EXPIRY') }}
        </span>
        <div class="flex flex-wrap items-center gap-3">
          <Select v-model="expiryChoice" :options="expiryOptions" />
          <Input
            v-if="expiryChoice === EXPIRY_CHOICES.CUSTOM"
            v-model="customDate"
            type="date"
            :aria-label="$t('MCP_TOKENS.CREATE.EXPIRY_DATE')"
          />
        </div>
        <p
          v-if="expiryChoice === EXPIRY_CHOICES.NEVER"
          class="mb-0 text-xs text-n-amber-11"
        >
          {{ $t('MCP_TOKENS.CREATE.NEVER_WARNING') }}
        </p>
      </div>
    </div>
  </Dialog>
</template>
