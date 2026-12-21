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
    });
    expect(useAlert).toHaveBeenCalledWith('MAIL_DRAFTS.SENT');
  });

  it('shows the server error when the list fails to load', async () => {
    MailDraftsAPI.get.mockRejectedValue({
      response: { data: { error: 'Something broke' } },
    });
    const wrapper = await mountView();

    expect(wrapper.text()).toContain('Something broke');
  });
});
