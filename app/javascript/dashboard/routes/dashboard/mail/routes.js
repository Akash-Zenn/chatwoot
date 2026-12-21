import { frontendURL } from 'dashboard/helper/URLHelper';
import {
  ROLES,
  CONVERSATION_PERMISSIONS,
} from 'dashboard/constants/permissions.js';
import MailDraftsView from './MailDraftsView.vue';

export const routes = [
  {
    path: frontendURL('accounts/:accountId/mail/:draftId?'),
    name: 'mail_drafts',
    component: MailDraftsView,
    meta: {
      permissions: [...ROLES, ...CONVERSATION_PERMISSIONS],
    },
  },
];
