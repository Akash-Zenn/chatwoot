<script setup>
// The files a rep attaches to a mail draft: uploaded as soon as they are picked or dropped, then
// saved with the draft's other edits as a list of signed ids. The estimate PDF, when there is one,
// is listed first and can't be removed.
import { computed, useTemplateRef } from 'vue';
import { useI18n } from 'vue-i18n';
import { useDropZone } from '@vueuse/core';
import { getFileInfo } from '@chatwoot/utils';
import { useAlert } from 'dashboard/composables';
import { uploadFile } from 'dashboard/helper/uploadHelper';
import { formatBytes } from 'shared/helpers/FileHelper';

import Button from 'dashboard/components-next/button/Button.vue';
import FileIcon from 'dashboard/components-next/icon/FileIcon.vue';
import Spinner from 'dashboard/components-next/spinner/Spinner.vue';

const props = defineProps({
  // The estimate PDF ({ filename, byte_size, file_url }), or null.
  pdf: { type: Object, default: null },
  disabled: { type: Boolean, default: false },
});
// Matches MailDraft::FILES_LIMIT and FILES_MAX_BYTES.
const MAX_FILES = 10;
const MAX_TOTAL_MB = 25;
const MAX_TOTAL_BYTES = MAX_TOTAL_MB * 1024 * 1024;

// A file has no `signed_id` until its upload finishes.
const files = defineModel({ type: Array, required: true });

const { t } = useI18n();

const dropZone = useTemplateRef('dropZone');
const fileInput = useTemplateRef('fileInput');

const describe = file => {
  const extension = getFileInfo(file.filename).type;
  const size = formatBytes(file.byte_size, 1);
  return {
    extension,
    details: extension ? `${extension.toUpperCase()} · ${size}` : size,
  };
};

const pdfRow = computed(() =>
  props.pdf ? { file: props.pdf, ...describe(props.pdf) } : null
);

const fileRows = computed(() =>
  files.value.map((file, index) => ({
    file,
    key: file.signed_id || `uploading-${index}`,
    isUploading: !file.signed_id,
    ...describe(file),
  }))
);

const usedBytes = () =>
  files.value.reduce((sum, file) => sum + (file.byte_size || 0), 0) +
  (props.pdf?.byte_size || 0);

const uploadPendingFile = async ({ upload, ...details }) => {
  try {
    const { blobId, fileUrl } = await uploadFile(upload);
    return { ...details, signed_id: blobId, file_url: fileUrl };
  } catch (error) {
    useAlert(t('MAIL_DRAFTS.FILES.UPLOAD_ERROR', { fileName: upload.name }));
    return null;
  }
};

const addFiles = async selectedFiles => {
  if (props.disabled) return;

  let remainingBytes = MAX_TOTAL_BYTES - usedBytes();
  const remainingSlots = MAX_FILES - files.value.length;
  const accepted = [];
  Array.from(selectedFiles ?? []).forEach(file => {
    if (!file.size) return;
    if (accepted.length >= remainingSlots) {
      useAlert(t('MAIL_DRAFTS.FILES.LIMIT', { count: MAX_FILES }));
    } else if (file.size > remainingBytes) {
      useAlert(
        t('MAIL_DRAFTS.FILES.TOO_LARGE', {
          fileName: file.name,
          size: MAX_TOTAL_MB,
        })
      );
    } else {
      accepted.push(file);
      remainingBytes -= file.size;
    }
  });

  const pendingFiles = accepted.map(file => ({
    filename: file.name,
    content_type: file.type || 'application/octet-stream',
    byte_size: file.size,
    upload: file,
  }));
  if (!pendingFiles.length) return;

  // The model only reflects a write once the parent re-renders, so a selection
  // is added in one write and settled in another instead of file by file.
  files.value = [...files.value, ...pendingFiles];
  const uploadedFiles = await Promise.all(pendingFiles.map(uploadPendingFile));

  const uploadedByFile = new Map(
    pendingFiles.map(({ upload }, index) => [upload, uploadedFiles[index]])
  );
  files.value = files.value
    .map(file =>
      uploadedByFile.has(file.upload) ? uploadedByFile.get(file.upload) : file
    )
    .filter(Boolean);
};

const onFileInputChange = event => {
  addFiles(event.target.files);
  event.target.value = '';
};

const removeFile = file => {
  files.value = files.value.filter(item => item !== file);
};

const { isOverDropZone } = useDropZone(dropZone, { onDrop: addFiles });
</script>

<template>
  <div class="flex flex-col gap-1">
    <span class="text-sm font-medium text-n-slate-12">
      {{ t('MAIL_DRAFTS.FILES.LABEL') }}
    </span>
    <div
      ref="dropZone"
      class="flex flex-wrap items-center gap-2 rounded-lg outline-dashed outline-1 outline-offset-4 transition-colors"
      :class="
        isOverDropZone && !disabled ? 'outline-n-brand' : 'outline-transparent'
      "
    >
      <a
        v-if="pdfRow"
        :href="pdfRow.file.file_url"
        target="_blank"
        rel="noopener noreferrer"
        class="flex items-center gap-2 max-w-full p-1.5 pe-3 rounded-lg border border-n-strong bg-n-alpha-1 hover:bg-n-alpha-2"
        :title="t('MAIL_DRAFTS.FILES.ESTIMATE_PDF')"
      >
        <span
          class="grid flex-shrink-0 rounded-md size-9 place-content-center bg-n-alpha-2 text-n-slate-11"
        >
          <FileIcon :file-type="pdfRow.extension" class="size-5" />
        </span>
        <span class="flex flex-col min-w-0">
          <span class="text-sm truncate text-n-slate-12 max-w-48">
            {{ pdfRow.file.filename }}
          </span>
          <span class="text-xs text-n-slate-11">
            {{ t('MAIL_DRAFTS.FILES.ESTIMATE_PDF') }} · {{ pdfRow.details }}
          </span>
        </span>
      </a>
      <div
        v-for="row in fileRows"
        :key="row.key"
        class="flex items-center gap-2 max-w-full p-1.5 rounded-lg border border-n-strong bg-n-alpha-1"
      >
        <span
          class="grid flex-shrink-0 rounded-md size-9 place-content-center bg-n-alpha-2 text-n-slate-11"
        >
          <Spinner v-if="row.isUploading" :size="16" />
          <FileIcon v-else :file-type="row.extension" class="size-5" />
        </span>
        <div class="flex flex-col min-w-0">
          <a
            v-if="row.file.file_url"
            :href="row.file.file_url"
            target="_blank"
            rel="noopener noreferrer"
            class="text-sm truncate text-n-slate-12 max-w-48 hover:underline"
            :title="row.file.filename"
          >
            {{ row.file.filename }}
          </a>
          <span
            v-else
            class="text-sm truncate text-n-slate-12 max-w-48"
            :title="row.file.filename"
          >
            {{ row.file.filename }}
          </span>
          <span class="text-xs text-n-slate-11">
            {{
              row.isUploading ? t('MAIL_DRAFTS.FILES.UPLOADING') : row.details
            }}
          </span>
        </div>
        <Button
          v-if="!disabled"
          v-tooltip.top="t('MAIL_DRAFTS.FILES.REMOVE')"
          type="button"
          ghost
          slate
          xs
          icon="i-lucide-x"
          class="flex-shrink-0"
          @click="removeFile(row.file)"
        />
      </div>
      <template v-if="!disabled">
        <Button
          type="button"
          faded
          slate
          sm
          icon="i-lucide-paperclip"
          :label="t('MAIL_DRAFTS.FILES.ADD')"
          @click="fileInput.click()"
        />
        <input
          ref="fileInput"
          type="file"
          multiple
          class="sr-only"
          @change="onFileInputChange"
        />
      </template>
      <span
        v-else-if="!pdfRow && !fileRows.length"
        class="text-sm text-n-slate-11"
      >
        {{ t('MAIL_DRAFTS.FILES.NONE') }}
      </span>
    </div>
    <span v-if="!disabled" class="text-xs text-n-slate-11">
      {{
        t('MAIL_DRAFTS.FILES.HINT', { count: MAX_FILES, size: MAX_TOTAL_MB })
      }}
    </span>
  </div>
</template>
