import { flushPromises, shallowMount } from '@vue/test-utils';
import TabBar from 'dashboard/components-next/tabbar/TabBar.vue';
import NextButton from 'dashboard/components-next/button/Button.vue';
import MailDraftsAPI from 'dashboard/api/mailDrafts';
import { useAlert } from 'dashboard/composables';
import MailDraftsView from '../MailDraftsView.vue';

const route = { params: {}, query: {} };
const router = { push: vi.fn(), replace: vi.fn() };

vi.mock('vue-router', () => ({
  useRoute: () => route,
  useRouter: () => router,
}));

vi.mock('vue-i18n', () => ({
  useI18n: () => ({ t: key => key }),
}));

vi.mock('dashboard/composables', () => ({
  useAlert: vi.fn(),
}));

vi.mock('dashboard/composables/useAccount', () => ({
  useAccount: () => ({
    accountScopedRoute: (name, params) => ({ name, params }),
  }),
}));

vi.mock('dashboard/api/mailDrafts', () => ({
  default: {
    get: vi.fn(),
    update: vi.fn(),
    deliver: vi.fn(),
    discard: vi.fn(),
  },
}));

const draft = overrides => ({
  id: 1,
  code: 'ab3k9',
  kind: 'chat',
  status: 'pending',
  to_email: 'jane@acme.test',
  cc_emails: [],
  bcc_emails: [],
  files: [],
  pdf: null,
  subject: 'Your POD options',
  message: 'Hello',
  estimate_headline: null,
  customer_name: 'Jane',
  created_at: 1766311200,
  decided_by_name: null,
  decided_at: null,
  error: null,
  mine: false,
  conversation: { id: 7, inbox_name: 'Website', assignee_name: null },
  ...overrides,
});

const drafts = [
  draft({ id: 1, mine: true }),
  draft({ id: 2, status: 'sent' }),
  draft({ id: 3, mine: true, status: 'discarded' }),
];

const mountView = async () => {
  const wrapper = shallowMount(MailDraftsView, {
    global: { stubs: { 'router-link': true } },
  });
  await flushPromises();
  return wrapper;
};

const findButton = (wrapper, label) =>
  wrapper
    .findAllComponents(NextButton)
    .find(button => button.props('label') === label);

const clickButton = (wrapper, label) =>
  findButton(wrapper, label).vm.$emit('click');

describe('MailDraftsView', () => {
  beforeEach(() => {
    route.params = {};
    route.query = {};
    vi.clearAllMocks();
    MailDraftsAPI.get.mockResolvedValue({ data: { payload: drafts } });
  });

  it('counts the Mine, Pending and All tabs and opens Pending first', async () => {
    const wrapper = await mountView();
    const tabBar = wrapper.findComponent(TabBar);

    expect(tabBar.props('tabs').map(tab => [tab.key, tab.count])).toEqual([
      ['MINE', 2],
      ['PENDING', 1],
      ['ALL', 3],
    ]);
    expect(tabBar.props('initialActiveTab')).toBe(1);
  });

  it('sends the selected draft with the edited text', async () => {
    route.params = { draftId: '1' };
    MailDraftsAPI.deliver.mockResolvedValue({
      data: { payload: draft({ id: 1, status: 'sent', mine: true }) },
    });
    const wrapper = await mountView();

    wrapper.vm.message = 'New text';
    const sendButton = wrapper
      .findAllComponents(NextButton)
      .find(button => button.props('label') === 'MAIL_DRAFTS.ACTIONS.SEND');
    sendButton.vm.$emit('click');
    await flushPromises();

    expect(MailDraftsAPI.deliver).toHaveBeenCalledWith(1, {
      subject: 'Your POD options',
      message: 'New text',
      to_email: 'jane@acme.test',
      cc_emails: [],
      bcc_emails: [],
      files: [],
    });
    expect(useAlert).toHaveBeenCalledWith('MAIL_DRAFTS.SENT');
  });

  it('saves a changed recipient, copies and attached files', async () => {
    route.params = { draftId: '1' };
    const plan = { signed_id: 'blob-1', filename: 'plan.pdf', byte_size: 10 };
    MailDraftsAPI.update.mockResolvedValue({
      data: { payload: draft({ id: 1, mine: true }) },
    });
    const wrapper = await mountView();

    wrapper.vm.toEmail = 'sam@acme.test';
    wrapper.vm.ccEmails = ['ops@acme.test'];
    wrapper.vm.bccEmails = ['boss@zen.test'];
    wrapper.vm.files = [plan];
    await flushPromises();
    clickButton(wrapper, 'MAIL_DRAFTS.ACTIONS.SAVE');
    await flushPromises();

    expect(MailDraftsAPI.update).toHaveBeenCalledWith(1, {
      subject: 'Your POD options',
      message: 'Hello',
      to_email: 'sam@acme.test',
      cc_emails: ['ops@acme.test'],
      bcc_emails: ['boss@zen.test'],
      files: ['blob-1'],
    });
  });

  it('keeps Send disabled while a file is uploading', async () => {
    route.params = { draftId: '1' };
    const wrapper = await mountView();

    wrapper.vm.files = [{ filename: 'plan.pdf', byte_size: 10 }];
    await flushPromises();

    expect(
      findButton(wrapper, 'MAIL_DRAFTS.ACTIONS.SEND').attributes('disabled')
    ).toBe('true');
  });

  it('does not send while a typed CC address has not been added', async () => {
    route.params = { draftId: '1' };
    const wrapper = await mountView();

    wrapper.vm.unaddedCopy.cc = 'ops@acme.test';
    clickButton(wrapper, 'MAIL_DRAFTS.ACTIONS.SEND');
    await flushPromises();

    expect(MailDraftsAPI.deliver).not.toHaveBeenCalled();
    expect(useAlert).toHaveBeenCalledWith('MAIL_DRAFTS.FIELDS.UNADDED_ADDRESS');
  });

  it('shows the server error when the list fails to load', async () => {
    MailDraftsAPI.get.mockRejectedValue({
      response: { data: { error: 'Something broke' } },
    });
    const wrapper = await mountView();

    expect(wrapper.text()).toContain('Something broke');
  });
});
