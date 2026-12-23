<script setup>
import { computed, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import { useAlert } from 'dashboard/composables';
import { useMapGetter } from 'dashboard/composables/store';
import { copyTextToClipboard } from 'shared/helpers/clipboard';
import { dateFormat } from 'shared/helpers/timeHelper';
import Dialog from 'dashboard/components-next/dialog/Dialog.vue';
import Input from 'dashboard/components-next/input/Input.vue';
import Select from 'dashboard/components-next/select/Select.vue';
import Button from 'dashboard/components-next/button/Button.vue';
import McpTokensAPI from 'dashboard/api/mcpTokens';
import ToolPicker from './ToolPicker.vue';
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

const emit = defineEmits(['saved']);

// An extra expiry choice when editing: leave the token's expiry as it is.
const KEEP_EXPIRY = 'keep';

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
// The token being edited, or null when creating one.
const editingToken = ref(null);

const isEditing = computed(() => Boolean(editingToken.value));

const agentOptions = computed(() =>
  agents.value.map(agent => ({
    value: agent.id,
    label: agent.available_name || agent.name,
  }))
);

const currentExpiryLabel = computed(() => {
  const current = editingToken.value?.expires_at;
  const date = current ? dateFormat(current) : t('MCP_TOKENS.NEVER');
  return t('MCP_TOKENS.EDIT.KEEP_EXPIRY', { date });
});

const expiryOptions = computed(() => {
  const options = Object.entries(EXPIRY_CHOICES).map(([key, value]) => ({
    value,
    label: t(`MCP_TOKENS.CREATE.EXPIRY_OPTIONS.${key}`),
  }));
  if (!isEditing.value) return options;
  return [{ value: KEEP_EXPIRY, label: currentExpiryLabel.value }, ...options];
});

// Which strings the dialog shows: creating, editing, or the new token's one-time view.
const dialogTextKey = computed(() => {
  if (createdToken.value) return 'CREATED';
  return isEditing.value ? 'EDIT' : 'CREATE';
});

const keepsExpiry = computed(() => expiryChoice.value === KEEP_EXPIRY);

const expiresAt = computed(() =>
  expiresAtFor(expiryChoice.value, customDate.value)
);

const canSubmit = computed(
  () =>
    name.value.trim() &&
    userId.value &&
    selectedTools.value.length &&
    (keepsExpiry.value || expiresAt.value !== undefined)
);

const reset = mcpToken => {
  editingToken.value = mcpToken;
  customDate.value = '';
  createdToken.value = '';
  if (mcpToken) {
    name.value = mcpToken.name;
    userId.value = mcpToken.user.id;
    selectedTools.value = [...mcpToken.tools];
    expiryChoice.value = KEEP_EXPIRY;
    return;
  }
  name.value = '';
  userId.value = '';
  // Tools that change data are opt-in.
  selectedTools.value = props.tools
    .filter(tool => tool.read_only)
    .map(tool => tool.name);
  expiryChoice.value = EXPIRY_CHOICES.DAYS_30;
};

// Opens the dialog to create a token, or to edit the given one.
const open = (mcpToken = null) => {
  reset(mcpToken);
  dialogRef.value.open();
};

const close = () => {
  dialogRef.value.close();
};

const createToken = async () => {
  const { data } = await McpTokensAPI.create({
    name: name.value.trim(),
    user_id: userId.value,
    tools: selectedTools.value,
    expires_at: expiresAt.value,
  });
  createdToken.value = data.token;
};

const updateToken = async () => {
  const changes = { name: name.value.trim(), tools: selectedTools.value };
  if (!keepsExpiry.value) changes.expires_at = expiresAt.value;
  await McpTokensAPI.update(editingToken.value.id, changes);
  useAlert(t('MCP_TOKENS.EDIT.SUCCESS'));
  close();
};

const submit = async () => {
  if (createdToken.value) {
    close();
    return;
  }
  if (!canSubmit.value) return;

  isSubmitting.value = true;
  try {
    if (isEditing.value) {
      await updateToken();
    } else {
      await createToken();
    }
    emit('saved');
  } catch (error) {
    const fallback = isEditing.value
      ? t('MCP_TOKENS.EDIT.ERROR')
      : t('MCP_TOKENS.CREATE.ERROR');
    useAlert(error.response?.data?.message || fallback);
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
    width="2xl"
    overflow-y-auto
    :title="$t(`MCP_TOKENS.${dialogTextKey}.TITLE`)"
    :description="$t(`MCP_TOKENS.${dialogTextKey}.DESCRIPTION`)"
    :confirm-button-label="$t(`MCP_TOKENS.${dialogTextKey}.SUBMIT`)"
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
          :disabled="isEditing"
        />
        <span v-if="isEditing" class="text-xs text-n-slate-11">
          {{ $t('MCP_TOKENS.EDIT.ACTS_AS_FIXED') }}
        </span>
      </div>

      <div class="flex flex-col gap-2">
        <div class="flex flex-col gap-0.5">
          <span class="text-sm font-medium text-n-slate-12">
            {{ $t('MCP_TOKENS.CREATE.TOOLS') }}
          </span>
          <span class="text-xs text-n-slate-11">
            {{ $t('MCP_TOKENS.CREATE.TOOLS_HINT') }}
          </span>
        </div>
        <ToolPicker v-model="selectedTools" :tools="tools" />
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
