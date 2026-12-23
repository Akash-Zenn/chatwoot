<script setup>
import { computed, onMounted, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import { useStore } from 'vuex';
import { useAlert } from 'dashboard/composables';
import { copyTextToClipboard } from 'shared/helpers/clipboard';
import Button from 'dashboard/components-next/button/Button.vue';
import Dialog from 'dashboard/components-next/dialog/Dialog.vue';
import { BaseTable } from 'dashboard/components-next/table';
import BaseSettingsHeader from '../components/BaseSettingsHeader.vue';
import SettingsLayout from '../SettingsLayout.vue';
import McpTokensAPI from 'dashboard/api/mcpTokens';
import McpTokenRow from './McpTokenRow.vue';
import TokenDialog from './TokenDialog.vue';

const { t } = useI18n();
const store = useStore();

const mcpTokens = ref([]);
const tools = ref([]);
const isLoading = ref(true);
const tokenDialogRef = ref(null);
const revokeDialogRef = ref(null);
const tokenToRevoke = ref(null);
const isRevoking = ref(false);

const serverUrl = `${window.location.origin}/mcp`;

const tableHeaders = computed(() => [
  t('MCP_TOKENS.TABLE.NAME'),
  t('MCP_TOKENS.TABLE.ACTS_AS'),
  t('MCP_TOKENS.TABLE.TOOLS'),
  t('MCP_TOKENS.TABLE.EXPIRES'),
  t('MCP_TOKENS.TABLE.LAST_USED'),
  t('MCP_TOKENS.TABLE.STATUS'),
  t('MCP_TOKENS.TABLE.ACTIONS'),
]);

const fetchTokens = async () => {
  try {
    const { data } = await McpTokensAPI.get();
    mcpTokens.value = data.payload;
  } catch {
    useAlert(t('MCP_TOKENS.LOAD_ERROR'));
  }
};

const copyServerUrl = async () => {
  await copyTextToClipboard(serverUrl);
  useAlert(t('MCP_TOKENS.COPIED'));
};

const openCreateDialog = () => {
  tokenDialogRef.value.open();
};

const openEditDialog = mcpToken => {
  tokenDialogRef.value.open(mcpToken);
};

const openRevokeDialog = mcpToken => {
  tokenToRevoke.value = mcpToken;
  revokeDialogRef.value.open();
};

const revoke = async () => {
  isRevoking.value = true;
  try {
    await McpTokensAPI.delete(tokenToRevoke.value.id);
    useAlert(t('MCP_TOKENS.REVOKE.SUCCESS'));
    revokeDialogRef.value.close();
    await fetchTokens();
  } catch {
    useAlert(t('MCP_TOKENS.REVOKE.ERROR'));
  } finally {
    isRevoking.value = false;
  }
};

onMounted(async () => {
  store.dispatch('agents/get');
  try {
    const [, toolsResponse] = await Promise.all([
      fetchTokens(),
      McpTokensAPI.getTools(),
    ]);
    tools.value = toolsResponse.data.payload;
  } catch {
    useAlert(t('MCP_TOKENS.LOAD_ERROR'));
  } finally {
    isLoading.value = false;
  }
});
</script>

<template>
  <SettingsLayout
    :is-loading="isLoading"
    :loading-message="$t('MCP_TOKENS.LOADING')"
    :no-records-found="!mcpTokens.length"
    :no-records-message="$t('MCP_TOKENS.EMPTY')"
  >
    <template #header>
      <BaseSettingsHeader
        :title="$t('MCP_TOKENS.TITLE')"
        :description="$t('MCP_TOKENS.DESCRIPTION')"
      >
        <template #meta>
          <div class="flex flex-wrap items-center gap-2 mt-2">
            <span class="text-sm font-medium text-n-slate-12">
              {{ $t('MCP_TOKENS.SERVER_URL') }}
            </span>
            <code
              class="px-2 py-1 text-sm rounded-md bg-n-slate-3 text-n-slate-12"
            >
              {{ serverUrl }}
            </code>
            <Button
              v-tooltip.top="$t('MCP_TOKENS.COPY')"
              icon="i-lucide-copy"
              slate
              faded
              xs
              @click="copyServerUrl"
            />
          </div>
        </template>
        <template #actions>
          <Button
            blue
            size="sm"
            :label="$t('MCP_TOKENS.CREATE_BUTTON')"
            :disabled="!tools.length"
            @click="openCreateDialog"
          />
        </template>
      </BaseSettingsHeader>
    </template>
    <template #body>
      <BaseTable :headers="tableHeaders" :items="mcpTokens">
        <template #row="{ items }">
          <McpTokenRow
            v-for="mcpToken in items"
            :key="mcpToken.id"
            :mcp-token="mcpToken"
            @edit="openEditDialog"
            @revoke="openRevokeDialog"
          />
        </template>
      </BaseTable>
    </template>
  </SettingsLayout>

  <TokenDialog
    ref="tokenDialogRef"
    :tools="tools"
    :server-url="serverUrl"
    @saved="fetchTokens"
  />

  <Dialog
    ref="revokeDialogRef"
    type="alert"
    :title="$t('MCP_TOKENS.REVOKE.TITLE')"
    :description="
      $t('MCP_TOKENS.REVOKE.MESSAGE', { name: tokenToRevoke?.name || '' })
    "
    :confirm-button-label="$t('MCP_TOKENS.REVOKE.CONFIRM')"
    :is-loading="isRevoking"
    @confirm="revoke"
  />
</template>
