<script setup>
import { computed, ref, watch, onMounted } from 'vue';
import { useRoute, useRouter } from 'vue-router';
import { useI18n } from 'vue-i18n';
import { useAlert } from 'dashboard/composables';
import { useAccount } from 'dashboard/composables/useAccount';
import { dynamicTime } from 'shared/helpers/timeHelper';
import MailDraftsAPI from 'dashboard/api/mailDrafts';
import TabBar from 'dashboard/components-next/tabbar/TabBar.vue';
import Button from 'dashboard/components-next/button/Button.vue';
import Input from 'dashboard/components-next/input/Input.vue';
import TextArea from 'dashboard/components-next/textarea/TextArea.vue';
import Dialog from 'dashboard/components-next/dialog/Dialog.vue';
import Spinner from 'dashboard/components-next/spinner/Spinner.vue';
import TagInput from 'dashboard/components-next/taginput/TagInput.vue';
import MailDraftFiles from './MailDraftFiles.vue';

const TABS = ['MINE', 'PENDING', 'ALL'];
const DEFAULT_TAB = 'PENDING';
const MESSAGE_MAX_LENGTH = 5000;
const SUBJECT_MAX_LENGTH = 150;
const STATUS_CLASSES = {
  pending: 'bg-n-amber-3 text-n-amber-11',
  sending: 'bg-n-blue-3 text-n-blue-11',
  sent: 'bg-n-teal-3 text-n-teal-11',
  discarded: 'bg-n-slate-3 text-n-slate-11',
  failed: 'bg-n-ruby-3 text-n-ruby-11',
};

const { t } = useI18n();
const route = useRoute();
const router = useRouter();
const { accountScopedRoute } = useAccount();

const drafts = ref([]);
const isFetching = ref(false);
const loadError = ref('');
const subject = ref('');
const message = ref('');
const toEmail = ref('');
const ccEmails = ref([]);
const bccEmails = ref([]);
const files = ref([]);
// Text typed into CC or BCC but not yet added as an address (Enter or comma adds it).
const unaddedCopy = ref({ cc: '', bcc: '' });
const busyAction = ref('');
const discardDialog = ref(null);

const COPY_FIELDS = [
  { key: 'cc', label: 'CC', model: ccEmails },
  { key: 'bcc', label: 'BCC', model: bccEmails },
];

const activeTab = computed(() => {
  const tab = String(route.query.tab || '').toUpperCase();
  return TABS.includes(tab) ? tab : DEFAULT_TAB;
});

const draftsByTab = computed(() => ({
  MINE: drafts.value.filter(draft => draft.mine),
  PENDING: drafts.value.filter(draft => draft.status === 'pending'),
  ALL: drafts.value,
}));

const tabs = computed(() =>
  TABS.map(key => ({
    key,
    label: t(`MAIL_DRAFTS.TABS.${key}`),
    count: draftsByTab.value[key].length,
  }))
);

const visibleDrafts = computed(() => draftsByTab.value[activeTab.value]);

const selectedDraft = computed(() =>
  drafts.value.find(draft => String(draft.id) === route.params.draftId)
);

const isPending = computed(() => selectedDraft.value?.status === 'pending');
const isChatEmail = computed(() => selectedDraft.value?.kind === 'chat');

const sameList = (one, other) => one.join('\n') === other.join('\n');
const signedIds = list => list.map(file => file.signed_id);

const isUploading = computed(() => files.value.some(file => !file.signed_id));

const hasChanges = computed(() => {
  const draft = selectedDraft.value;
  if (!draft) return false;
  return (
    subject.value !== draft.subject ||
    (isChatEmail.value && message.value !== (draft.message || '')) ||
    toEmail.value.trim() !== draft.to_email ||
    !sameList(ccEmails.value, draft.cc_emails || []) ||
    !sameList(bccEmails.value, draft.bcc_emails || []) ||
    !sameList(signedIds(files.value), signedIds(draft.files || []))
  );
});

const canSubmit = computed(
  () =>
    !busyAction.value &&
    !isUploading.value &&
    !!subject.value.trim() &&
    !!toEmail.value.trim()
);

const editPayload = () => {
  const payload = {
    subject: subject.value.trim(),
    to_email: toEmail.value.trim(),
    cc_emails: ccEmails.value,
    bcc_emails: bccEmails.value,
    files: signedIds(files.value),
  };
  if (isChatEmail.value) payload.message = message.value.trim();
  return payload;
};

const resetForm = () => {
  const draft = selectedDraft.value;
  subject.value = draft?.subject || '';
  message.value = draft?.message || '';
  toEmail.value = draft?.to_email || '';
  ccEmails.value = [...(draft?.cc_emails || [])];
  bccEmails.value = [...(draft?.bcc_emails || [])];
  files.value = [...(draft?.files || [])];
  unaddedCopy.value = { cc: '', bcc: '' };
};

// Adding an address clears what was typed for it.
watch(ccEmails, () => {
  unaddedCopy.value.cc = '';
});
watch(bccEmails, () => {
  unaddedCopy.value.bcc = '';
});

// An address typed but not added would otherwise be left out without a word.
const hasUnaddedCopy = () => {
  const field = ['cc', 'bcc'].find(key => unaddedCopy.value[key].trim());
  if (!field) return false;
  useAlert(
    t('MAIL_DRAFTS.FIELDS.UNADDED_ADDRESS', {
      address: unaddedCopy.value[field].trim(),
      field: field.toUpperCase(),
    })
  );
  return true;
};

watch(selectedDraft, (draft, previous) => {
  if (draft?.id !== previous?.id || draft?.status !== previous?.status) {
    resetForm();
  }
});

// Our errors carry `error`; a rejected edit (422) carries `message`.
const errorMessage = (error, fallback) =>
  error?.response?.data?.error || error?.response?.data?.message || fallback;

const fetchDrafts = async () => {
  isFetching.value = true;
  loadError.value = '';
  try {
    const { data } = await MailDraftsAPI.get();
    drafts.value = data.payload;
  } catch (error) {
    loadError.value = errorMessage(error, t('MAIL_DRAFTS.LOAD_ERROR'));
  } finally {
    isFetching.value = false;
  }
};

const replaceDraft = updated => {
  if (!updated) return;
  drafts.value = drafts.value.map(draft =>
    draft.id === updated.id ? updated : draft
  );
};

const runAction = async (action, request, successMessage) => {
  busyAction.value = action;
  try {
    const { data } = await request();
    replaceDraft(data.payload);
    useAlert(successMessage(data.payload));
  } catch (error) {
    useAlert(errorMessage(error, t('MAIL_DRAFTS.ACTION_ERROR')));
    // A failed send leaves the draft waiting with its error; show that.
    await fetchDrafts();
  } finally {
    busyAction.value = '';
  }
};

const saveChanges = () =>
  !hasUnaddedCopy() &&
  runAction(
    'save',
    () => MailDraftsAPI.update(selectedDraft.value.id, editPayload()),
    () => t('MAIL_DRAFTS.SAVED')
  );

const sendDraft = () =>
  !hasUnaddedCopy() &&
  runAction(
    'send',
    () => MailDraftsAPI.deliver(selectedDraft.value.id, editPayload()),
    draft => t('MAIL_DRAFTS.SENT', { email: draft.to_email })
  );

const confirmDiscard = async () => {
  discardDialog.value?.close();
  await runAction(
    'discard',
    () => MailDraftsAPI.discard(selectedDraft.value.id),
    () => t('MAIL_DRAFTS.DISCARDED')
  );
};

const selectTab = tab => {
  router.replace({ query: { ...route.query, tab: tab.key.toLowerCase() } });
};

const openDraft = draft => {
  router.push({
    name: 'mail_drafts',
    params: { ...route.params, draftId: draft.id },
    query: route.query,
  });
};

const conversationRoute = draft =>
  accountScopedRoute('inbox_conversation', {
    conversation_id: draft.conversation.id,
  });

const timeAgo = unixTime => dynamicTime(unixTime);

const decidedLine = draft =>
  t('MAIL_DRAFTS.FIELDS.DECIDED', {
    status: t(`MAIL_DRAFTS.STATUS.${draft.status}`),
    name: draft.decided_by_name || t('MAIL_DRAFTS.FIELDS.DECIDED_UNKNOWN'),
  });

onMounted(fetchDrafts);
</script>

<template>
  <section class="flex w-full h-full min-w-0 bg-n-surface-1">
    <div
      class="flex-col h-full w-full lg:min-w-[22rem] lg:max-w-[22rem] ltr:border-r rtl:border-l border-n-weak"
      :class="selectedDraft ? 'hidden lg:flex' : 'flex'"
    >
      <header class="flex flex-col gap-3 px-4 pt-4 pb-2">
        <div class="flex items-center justify-between gap-2">
          <div class="min-w-0">
            <h1 class="text-lg font-medium text-n-slate-12">
              {{ t('MAIL_DRAFTS.TITLE') }}
            </h1>
            <p class="text-xs text-n-slate-11">
              {{ t('MAIL_DRAFTS.DESCRIPTION') }}
            </p>
          </div>
          <Button
            icon="i-lucide-refresh-cw"
            variant="ghost"
            color="slate"
            size="sm"
            :is-loading="isFetching"
            :title="t('MAIL_DRAFTS.ACTIONS.REFRESH')"
            @click="fetchDrafts"
          />
        </div>
        <TabBar
          :tabs="tabs"
          :initial-active-tab="TABS.indexOf(activeTab)"
          @tab-changed="selectTab"
        />
      </header>

      <div class="flex flex-col flex-1 gap-0.5 px-2 pb-4 overflow-y-auto">
        <p v-if="loadError" class="p-4 text-sm text-center text-n-ruby-11">
          {{ loadError }}
        </p>
        <div
          v-else-if="isFetching && !drafts.length"
          class="flex justify-center my-4"
        >
          <Spinner class="text-n-brand" />
        </div>
        <p
          v-else-if="!visibleDrafts.length"
          class="p-4 text-sm font-medium text-center text-n-slate-10"
        >
          {{ t(`MAIL_DRAFTS.EMPTY.${activeTab}`) }}
        </p>
        <button
          v-for="draft in visibleDrafts"
          :key="draft.id"
          type="button"
          class="flex flex-col gap-1 p-3 text-start rounded-lg hover:bg-n-alpha-1 dark:hover:bg-n-alpha-3"
          :class="
            draft.id === selectedDraft?.id
              ? 'bg-n-alpha-1 dark:bg-n-alpha-3'
              : ''
          "
          @click="openDraft(draft)"
        >
          <div class="flex items-center justify-between gap-2">
            <span class="text-sm font-medium truncate text-n-slate-12">
              {{ draft.customer_name || draft.to_email }}
            </span>
            <span
              class="shrink-0 px-1.5 py-0.5 text-xs rounded-md"
              :class="STATUS_CLASSES[draft.status]"
            >
              {{ t(`MAIL_DRAFTS.STATUS.${draft.status}`) }}
            </span>
          </div>
          <span class="text-sm truncate text-n-slate-11">
            {{ draft.subject }}
          </span>
          <span class="text-xs text-n-slate-10">
            {{ t(`MAIL_DRAFTS.KIND.${draft.kind}`) }} ·
            {{ draft.conversation.inbox_name }} ·
            {{ timeAgo(draft.created_at) }}
          </span>
        </button>
      </div>
    </div>

    <div
      v-if="!selectedDraft"
      class="items-center justify-center flex-1 hidden lg:flex"
    >
      <div class="flex flex-col items-center gap-2 text-n-slate-11">
        <span class="i-lucide-mail size-10" />
        <span class="text-sm font-medium">{{ t('MAIL_DRAFTS.SELECT') }}</span>
      </div>
    </div>

    <article v-else class="flex flex-col flex-1 min-w-0 overflow-y-auto">
      <header
        class="flex flex-wrap items-center justify-between gap-3 px-6 py-4 border-b border-n-weak"
      >
        <div class="flex items-center min-w-0 gap-2">
          <Button
            icon="i-lucide-arrow-left"
            variant="ghost"
            color="slate"
            size="sm"
            class="lg:hidden"
            @click="router.push({ name: 'mail_drafts', query: route.query })"
          />
          <h2 class="text-base font-medium truncate text-n-slate-12">
            {{ selectedDraft.subject }}
          </h2>
          <span
            class="shrink-0 px-1.5 py-0.5 text-xs rounded-md"
            :class="STATUS_CLASSES[selectedDraft.status]"
          >
            {{ t(`MAIL_DRAFTS.STATUS.${selectedDraft.status}`) }}
          </span>
        </div>
        <router-link :to="conversationRoute(selectedDraft)">
          <Button
            icon="i-lucide-message-circle"
            variant="faded"
            color="slate"
            size="sm"
            :label="t('MAIL_DRAFTS.ACTIONS.OPEN_CONVERSATION')"
          />
        </router-link>
      </header>

      <div class="flex flex-col gap-6 px-6 py-5 max-w-3xl">
        <dl class="grid grid-cols-[auto_1fr] gap-x-6 gap-y-2 text-sm">
          <dt class="text-n-slate-11">
            {{ t('MAIL_DRAFTS.FIELDS.CUSTOMER') }}
          </dt>
          <dd class="text-n-slate-12">
            {{ selectedDraft.customer_name || '—' }}
          </dd>
          <dt class="text-n-slate-11">{{ t('MAIL_DRAFTS.FIELDS.INBOX') }}</dt>
          <dd class="text-n-slate-12">
            {{ selectedDraft.conversation.inbox_name }}
          </dd>
          <dt class="text-n-slate-11">
            {{ t('MAIL_DRAFTS.FIELDS.ASSIGNEE') }}
          </dt>
          <dd class="text-n-slate-12">
            {{
              selectedDraft.conversation.assignee_name ||
              t('MAIL_DRAFTS.FIELDS.UNASSIGNED')
            }}
          </dd>
          <dt class="text-n-slate-11">
            {{ t('MAIL_DRAFTS.FIELDS.CREATED') }}
          </dt>
          <dd class="text-n-slate-12">
            {{ timeAgo(selectedDraft.created_at) }} ·
            {{ t(`MAIL_DRAFTS.KIND.${selectedDraft.kind}`) }}
          </dd>
          <dt class="text-n-slate-11">{{ t('MAIL_DRAFTS.FIELDS.CODE') }}</dt>
          <dd class="font-mono text-n-slate-12">{{ selectedDraft.code }}</dd>
          <template v-if="selectedDraft.decided_at && !isPending">
            <dt />
            <dd class="text-n-slate-11">
              {{ decidedLine(selectedDraft) }} ·
              {{ timeAgo(selectedDraft.decided_at) }}
            </dd>
          </template>
        </dl>

        <p
          v-if="selectedDraft.error"
          class="px-3 py-2 text-sm rounded-lg bg-n-ruby-3 text-n-ruby-11"
        >
          {{
            t('MAIL_DRAFTS.FIELDS.LAST_ERROR', { error: selectedDraft.error })
          }}
        </p>

        <div class="flex flex-col gap-4">
          <Input
            v-model="toEmail"
            type="email"
            :label="t('MAIL_DRAFTS.FIELDS.TO')"
            :disabled="!isPending"
          />
          <div
            v-for="copy in COPY_FIELDS"
            :key="copy.key"
            class="flex flex-col gap-1"
          >
            <span class="text-sm font-medium text-n-slate-12">
              {{ t(`MAIL_DRAFTS.FIELDS.${copy.label}`) }}
            </span>
            <div
              v-if="isPending"
              class="px-3 py-1.5 rounded-lg outline outline-1 outline-n-weak focus-within:outline-n-brand bg-n-alpha-black2"
            >
              <TagInput
                v-model="copy.model.value"
                type="email"
                :placeholder="t('MAIL_DRAFTS.FIELDS.COPY_PLACEHOLDER')"
                :auto-open-dropdown="false"
                @input="unaddedCopy[copy.key] = $event"
              />
            </div>
            <span v-else class="text-sm text-n-slate-12">
              {{ copy.model.value.join(', ') || '—' }}
            </span>
          </div>
        </div>

        <Input
          v-model="subject"
          :label="t('MAIL_DRAFTS.FIELDS.SUBJECT')"
          :disabled="!isPending"
          :maxlength="SUBJECT_MAX_LENGTH"
        />

        <TextArea
          v-if="isChatEmail"
          v-model="message"
          :label="t('MAIL_DRAFTS.FIELDS.MESSAGE')"
          :message="t('MAIL_DRAFTS.FIELDS.MESSAGE_HINT')"
          :disabled="!isPending"
          :max-length="MESSAGE_MAX_LENGTH"
          min-height="16rem"
          max-height="32rem"
          auto-height
          show-character-count
        />
        <div v-else class="flex flex-col gap-1">
          <span class="text-sm font-medium text-n-slate-12">
            {{ t('MAIL_DRAFTS.FIELDS.ESTIMATE') }}
          </span>
          <span class="text-2xl font-semibold text-n-slate-12">
            {{ selectedDraft.estimate_headline || '—' }}
          </span>
          <span class="text-xs text-n-slate-11">
            {{ t('MAIL_DRAFTS.FIELDS.ESTIMATE_HINT') }}
          </span>
        </div>

        <MailDraftFiles
          v-model="files"
          :pdf="selectedDraft.pdf"
          :disabled="!isPending"
        />

        <div v-if="isPending" class="flex flex-wrap gap-2">
          <Button
            icon="i-lucide-send"
            :label="t('MAIL_DRAFTS.ACTIONS.SEND')"
            :is-loading="busyAction === 'send'"
            :disabled="!canSubmit"
            @click="sendDraft"
          />
          <Button
            variant="faded"
            color="slate"
            :label="t('MAIL_DRAFTS.ACTIONS.SAVE')"
            :is-loading="busyAction === 'save'"
            :disabled="!canSubmit || !hasChanges"
            @click="saveChanges"
          />
          <Button
            variant="ghost"
            color="ruby"
            icon="i-lucide-trash-2"
            :label="t('MAIL_DRAFTS.ACTIONS.DISCARD')"
            :is-loading="busyAction === 'discard'"
            :disabled="!!busyAction"
            @click="discardDialog?.open()"
          />
        </div>
      </div>
    </article>

    <Dialog
      ref="discardDialog"
      type="alert"
      :title="t('MAIL_DRAFTS.ACTIONS.DISCARD')"
      :description="t('MAIL_DRAFTS.CONFIRM_DISCARD')"
      :confirm-button-label="t('MAIL_DRAFTS.ACTIONS.DISCARD')"
      @confirm="confirmDiscard"
    />
  </section>
</template>
