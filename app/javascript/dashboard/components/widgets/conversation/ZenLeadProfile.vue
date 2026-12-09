<script setup>
import { computed, reactive, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import { useAlert } from 'dashboard/composables';
import { useMapGetter, useStore } from 'dashboard/composables/store';
import { dynamicTime } from 'shared/helpers/timeHelper';
import Button from 'dashboard/components-next/button/Button.vue';
import Input from 'dashboard/components-next/input/Input.vue';

// ZenLead's profile of a lead, as the ZenSpace agent writes it onto the contact
// (zenlead_* custom attributes): how sure ZenLead is of its match, what it
// found, and what the customer said about it in the chat.
//
// The team can correct the details here. A save writes the changed zenlead_*
// attributes with who saved them (zenlead_edited_by) and when
// (zenlead_edited_at); the agent hears of it through Chatwoot's contact_updated
// webhook, keeps the edit over what ZenLead found and logs each change.
const props = defineProps({
  customAttributes: {
    type: Object,
    default: () => ({}),
  },
  contactId: {
    type: Number,
    default: null,
  },
});

const { t } = useI18n();
const store = useStore();
const currentUser = useMapGetter('getCurrentUser');

// Badge colours for the values the agent writes; any other value is neutral.
const NEUTRAL_BADGE = 'bg-n-slate-3 text-n-slate-11';
const MATCH_BADGES = {
  Matched: 'bg-n-teal-3 text-n-teal-11',
  Likely: 'bg-n-amber-3 text-n-amber-11',
  Unsure: NEUTRAL_BADGE,
  'Not found': 'bg-n-ruby-3 text-n-ruby-11',
};
const CUSTOMER_CHECK_BADGES = {
  Confirmed: 'bg-n-teal-3 text-n-teal-11',
  Corrected: 'bg-n-blue-3 text-n-blue-11',
  'Not them': 'bg-n-ruby-3 text-n-ruby-11',
};
const LINK_FIELDS = ['linkedin', 'website'];
const WEB_LINK = /^https?:\/\//i;

const valueOf = key => {
  const value = props.customAttributes?.[`zenlead_${key}`];
  return value === null || value === undefined ? '' : String(value).trim();
};

const linkText = value =>
  value.replace(/^https?:\/\/(www\.)?/i, '').replace(/\/+$/, '');

const match = computed(() => {
  const value = valueOf('match');
  if (!value) return null;
  const labels = {
    Matched: t('CONVERSATION_SIDEBAR.ZENLEAD.MATCH.MATCHED'),
    Likely: t('CONVERSATION_SIDEBAR.ZENLEAD.MATCH.LIKELY'),
    Unsure: t('CONVERSATION_SIDEBAR.ZENLEAD.MATCH.UNSURE'),
    'Not found': t('CONVERSATION_SIDEBAR.ZENLEAD.MATCH.NOT_FOUND'),
  };
  const label = labels[value] || value;
  const confidence = valueOf('confidence');
  return {
    value,
    class: MATCH_BADGES[value] || NEUTRAL_BADGE,
    text: confidence
      ? t('CONVERSATION_SIDEBAR.ZENLEAD.MATCH_WITH_CONFIDENCE', {
          match: label,
          confidence,
        })
      : label,
  };
});

const customerCheck = computed(() => {
  const value = valueOf('customer_check');
  if (!value) return null;
  const labels = {
    Confirmed: t('CONVERSATION_SIDEBAR.ZENLEAD.CUSTOMER_CHECK.CONFIRMED'),
    Corrected: t('CONVERSATION_SIDEBAR.ZENLEAD.CUSTOMER_CHECK.CORRECTED'),
    'Not them': t('CONVERSATION_SIDEBAR.ZENLEAD.CUSTOMER_CHECK.NOT_THEM'),
  };
  return {
    value,
    class: CUSTOMER_CHECK_BADGES[value] || NEUTRAL_BADGE,
    text: labels[value] || value,
  };
});

// The details the profile shows, and the ones the team can edit.
const fields = computed(() => [
  { key: 'title', label: t('CONVERSATION_SIDEBAR.ZENLEAD.FIELDS.TITLE') },
  {
    key: 'seniority',
    label: t('CONVERSATION_SIDEBAR.ZENLEAD.FIELDS.SENIORITY'),
  },
  { key: 'company', label: t('CONVERSATION_SIDEBAR.ZENLEAD.FIELDS.COMPANY') },
  { key: 'industry', label: t('CONVERSATION_SIDEBAR.ZENLEAD.FIELDS.INDUSTRY') },
  {
    key: 'company_size',
    label: t('CONVERSATION_SIDEBAR.ZENLEAD.FIELDS.COMPANY_SIZE'),
  },
  { key: 'location', label: t('CONVERSATION_SIDEBAR.ZENLEAD.FIELDS.LOCATION') },
  { key: 'linkedin', label: t('CONVERSATION_SIDEBAR.ZENLEAD.FIELDS.LINKEDIN') },
  { key: 'website', label: t('CONVERSATION_SIDEBAR.ZENLEAD.FIELDS.WEBSITE') },
]);

const details = computed(() =>
  fields.value
    .map(field => {
      const value = valueOf(field.key);
      // Only web links open: a contact's attributes can hold any text.
      const href =
        LINK_FIELDS.includes(field.key) && WEB_LINK.test(value) ? value : null;
      return { ...field, value, href, text: href ? linkText(value) : value };
    })
    .filter(detail => detail.value)
);

// The agent shows what ZenLead found even when it isn't sure of the match.
const isUnsure = computed(() => match.value?.value === 'Unsure');

// Why there are no details: nobody found, an unsure match, or not them.
const emptyMessage = computed(() => {
  if (customerCheck.value?.value === 'Not them') {
    return t('CONVERSATION_SIDEBAR.ZENLEAD.EMPTY.NOT_THEM');
  }
  if (match.value?.value === 'Not found') {
    return t('CONVERSATION_SIDEBAR.ZENLEAD.EMPTY.NOT_FOUND');
  }
  return t('CONVERSATION_SIDEBAR.ZENLEAD.EMPTY.UNSURE');
});

// Who last corrected the profile, and how long ago.
const editedBy = computed(() => {
  const name = valueOf('edited_by');
  const at = Date.parse(valueOf('edited_at'));
  if (!name || Number.isNaN(at)) return '';
  return t('CONVERSATION_SIDEBAR.ZENLEAD.EDITED_BY', {
    name,
    time: dynamicTime(Math.floor(at / 1000)),
  });
});

// The agent records an edit against its ZenLead lookup, so only a profile it
// wrote (one with a lookup id) can be edited.
const canEdit = computed(() =>
  Boolean(props.contactId && valueOf('person_id'))
);
const isEditing = ref(false);
const isSaving = ref(false);
const draft = reactive({});

const startEditing = () => {
  fields.value.forEach(({ key }) => {
    draft[key] = valueOf(key);
  });
  isEditing.value = true;
};

const cancelEditing = () => {
  isEditing.value = false;
};

// A link typed without its scheme still opens: "acme.com" → https://acme.com.
const cleaned = (key, value) => {
  const text = String(value ?? '').trim();
  return LINK_FIELDS.includes(key) && text && !WEB_LINK.test(text)
    ? `https://${text}`
    : text;
};

const save = async () => {
  const changes = {};
  fields.value.forEach(({ key }) => {
    const value = cleaned(key, draft[key]);
    if (value !== valueOf(key)) changes[`zenlead_${key}`] = value;
  });
  if (!Object.keys(changes).length) {
    isEditing.value = false;
    return;
  }

  const user = currentUser.value || {};
  isSaving.value = true;
  try {
    await store.dispatch('contacts/update', {
      id: props.contactId,
      customAttributes: {
        ...changes,
        zenlead_edited_by: user.name || user.email || '',
        zenlead_edited_at: new Date().toISOString(),
      },
    });
    isEditing.value = false;
    useAlert(t('CONVERSATION_SIDEBAR.ZENLEAD.SAVE_SUCCESS'));
  } catch {
    useAlert(t('CONVERSATION_SIDEBAR.ZENLEAD.SAVE_ERROR'));
  } finally {
    isSaving.value = false;
  }
};
</script>

<template>
  <div class="flex flex-col gap-3 px-2 text-sm">
    <div
      v-if="match || customerCheck || canEdit"
      class="flex items-start justify-between gap-2"
    >
      <div class="flex flex-wrap gap-1.5">
        <span
          v-if="match"
          data-test-id="zenlead-match"
          class="px-2 py-0.5 text-xs font-medium rounded-md"
          :class="match.class"
        >
          {{ match.text }}
        </span>
        <span
          v-if="customerCheck"
          data-test-id="zenlead-customer-check"
          class="px-2 py-0.5 text-xs font-medium rounded-md"
          :class="customerCheck.class"
        >
          {{ customerCheck.text }}
        </span>
      </div>
      <Button
        v-if="canEdit && !isEditing"
        data-test-id="zenlead-edit"
        :label="t('CONVERSATION_SIDEBAR.ZENLEAD.EDIT')"
        icon="i-lucide-pencil-line"
        class="shrink-0"
        sm
        slate
        link
        @click="startEditing"
      />
    </div>

    <form
      v-if="isEditing"
      data-test-id="zenlead-form"
      class="flex flex-col gap-2"
      @submit.prevent="save"
    >
      <Input
        v-for="field in fields"
        :id="`zenlead-${field.key}`"
        :key="field.key"
        v-model="draft[field.key]"
        :label="field.label"
        :disabled="isSaving"
        size="sm"
      />
      <div class="flex justify-end gap-2 pt-1">
        <Button
          type="button"
          data-test-id="zenlead-cancel"
          :label="t('CONVERSATION_SIDEBAR.ZENLEAD.CANCEL')"
          :disabled="isSaving"
          sm
          slate
          faded
          @click="cancelEditing"
        />
        <Button
          type="submit"
          data-test-id="zenlead-save"
          :label="t('CONVERSATION_SIDEBAR.ZENLEAD.SAVE')"
          :is-loading="isSaving"
          :disabled="isSaving"
          sm
        />
      </div>
    </form>

    <template v-else>
      <p
        v-if="isUnsure && details.length"
        data-test-id="zenlead-unsure-hint"
        class="m-0 text-xs text-n-amber-11"
      >
        {{ t('CONVERSATION_SIDEBAR.ZENLEAD.UNSURE_HINT') }}
      </p>
      <dl
        v-if="details.length"
        class="grid grid-cols-[auto_minmax(0,1fr)] gap-x-3 gap-y-1.5 m-0"
      >
        <template v-for="detail in details" :key="detail.key">
          <dt class="text-n-slate-11">{{ detail.label }}</dt>
          <dd class="m-0 text-n-slate-12 break-words">
            <a
              v-if="detail.href"
              :href="detail.href"
              target="_blank"
              rel="noopener noreferrer"
              class="inline-flex items-center gap-1 text-n-blue-11 hover:underline"
            >
              <span class="truncate">{{ detail.text }}</span>
              <i class="i-lucide-external-link shrink-0 size-3" />
            </a>
            <template v-else>{{ detail.text }}</template>
          </dd>
        </template>
      </dl>
      <p v-else data-test-id="zenlead-empty" class="m-0 text-n-slate-11">
        {{ emptyMessage }}
      </p>
      <p
        v-if="editedBy"
        data-test-id="zenlead-edited-by"
        class="m-0 text-xs text-n-slate-10"
      >
        {{ editedBy }}
      </p>
    </template>
  </div>
</template>
