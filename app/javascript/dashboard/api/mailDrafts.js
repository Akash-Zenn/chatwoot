/* global axios */
import ApiClient from './ApiClient';

// Emails to web chat customers waiting for the team's approval (the ZenSpace chat agent's drafts).
class MailDraftsAPI extends ApiClient {
  constructor() {
    super('mail_drafts', { accountScoped: true });
  }

  deliver(id, edit) {
    return axios.post(`${this.url}/${id}/deliver`, edit);
  }

  discard(id) {
    return axios.post(`${this.url}/${id}/discard`);
  }
}

export default new MailDraftsAPI();
