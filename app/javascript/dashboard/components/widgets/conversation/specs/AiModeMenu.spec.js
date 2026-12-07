import { flushPromises, shallowMount } from '@vue/test-utils';
import { createStore } from 'vuex';
import NextButton from 'dashboard/components-next/button/Button.vue';
import DropdownMenu from 'dashboard/components-next/dropdown-menu/DropdownMenu.vue';
import AiModeMenu from '../AiModeMenu.vue';
import { useAlert } from 'dashboard/composables';

vi.mock('vue-i18n', () => ({
  useI18n: () => ({ t: key => key }),
}));

vi.mock('dashboard/composables', () => ({
  useAlert: vi.fn(),
}));

describe('AiModeMenu', () => {
  const modes = ['Participate freely', 'Answer when tagged', 'Just watch'];
  const aiModeAttribute = {
    attribute_key: 'ai_mode',
    attribute_model: 'conversation_attribute',
    attribute_values: modes,
  };

  const mountMenu = ({
    agentBotIds = { 2: 1 },
    attributes = [aiModeAttribute],
    customAttributes = { ai_mode: 'Just watch', page_url: '/pricing' },
    updateCustomAttributes = vi.fn(),
  } = {}) => {
    const fetchAgentBotInbox = vi.fn();
    const store = createStore({
      getters: {
        'agentBots/getAgentBotIdForInbox': () => inboxId =>
          agentBotIds[inboxId],
        'attributes/getAttributesByModel': () => model =>
          attributes.filter(attribute => attribute.attribute_model === model),
      },
      actions: {
        'agentBots/fetchAgentBotInbox': fetchAgentBotInbox,
        updateCustomAttributes,
      },
    });
    const wrapper = shallowMount(AiModeMenu, {
      props: {
        chat: { id: 9, inbox_id: 2, custom_attributes: customAttributes },
      },
      global: { plugins: [store], directives: { onClickaway: {} } },
    });
    return { wrapper, fetchAgentBotInbox, updateCustomAttributes };
  };

  const openMenu = async wrapper => {
    wrapper.findComponent(NextButton).vm.$emit('click');
    await wrapper.vm.$nextTick();
    return wrapper.findComponent(DropdownMenu);
  };

  beforeEach(() => {
    useAlert.mockReset();
  });

  it('looks up the Agent Bot of an inbox it has not seen', () => {
    const { fetchAgentBotInbox } = mountMenu({ agentBotIds: {} });
    expect(fetchAgentBotInbox).toHaveBeenCalledWith(expect.anything(), 2);
  });

  it('does not look up an inbox whose Agent Bot is known', () => {
    const { fetchAgentBotInbox } = mountMenu();
    expect(fetchAgentBotInbox).not.toHaveBeenCalled();
  });

  it('shows the conversation mode when the inbox has an Agent Bot', () => {
    const { wrapper } = mountMenu();
    const button = wrapper.findComponent(NextButton);
    expect(button.exists()).toBe(true);
    expect(button.attributes('label')).toBe('Just watch');
  });

  it('shows a generic label while the conversation has no mode', () => {
    const { wrapper } = mountMenu({ customAttributes: {} });
    expect(wrapper.findComponent(NextButton).attributes('label')).toBe(
      'CONVERSATION.AI_MODE.LABEL'
    );
  });

  it('hides when the inbox has no Agent Bot', () => {
    const { wrapper } = mountMenu({ agentBotIds: { 2: '' } });
    expect(wrapper.findComponent(NextButton).exists()).toBe(false);
  });

  it('hides when the ai_mode attribute is not defined', () => {
    const { wrapper } = mountMenu({ attributes: [] });
    expect(wrapper.findComponent(NextButton).exists()).toBe(false);
  });

  it('lists the modes from the attribute, marking the current one', async () => {
    const { wrapper } = mountMenu();
    const menu = await openMenu(wrapper);
    expect(
      menu
        .props('menuItems')
        .map(({ label, isSelected }) => [label, isSelected])
    ).toEqual([
      ['Participate freely', false],
      ['Answer when tagged', false],
      ['Just watch', true],
    ]);
  });

  it('sets the chosen mode and keeps the other attributes', async () => {
    const { wrapper, updateCustomAttributes } = mountMenu();
    const menu = await openMenu(wrapper);
    menu.vm.$emit('action', { value: 'Answer when tagged' });
    await flushPromises();

    expect(updateCustomAttributes).toHaveBeenCalledWith(expect.anything(), {
      conversationId: 9,
      customAttributes: { ai_mode: 'Answer when tagged', page_url: '/pricing' },
    });
    expect(useAlert).toHaveBeenCalledWith('CONVERSATION.AI_MODE.SUCCESS');
    expect(wrapper.findComponent(DropdownMenu).exists()).toBe(false);
  });

  it('leaves the mode alone when the current one is chosen', async () => {
    const { wrapper, updateCustomAttributes } = mountMenu();
    const menu = await openMenu(wrapper);
    menu.vm.$emit('action', { value: 'Just watch' });
    await flushPromises();

    expect(updateCustomAttributes).not.toHaveBeenCalled();
    expect(useAlert).not.toHaveBeenCalled();
  });

  it('says so when the mode cannot be changed', async () => {
    const { wrapper } = mountMenu({
      updateCustomAttributes: vi.fn().mockRejectedValue(new Error('failed')),
    });
    const menu = await openMenu(wrapper);
    menu.vm.$emit('action', { value: 'Participate freely' });
    await flushPromises();

    expect(useAlert).toHaveBeenCalledWith('CONVERSATION.AI_MODE.ERROR');
  });
});
