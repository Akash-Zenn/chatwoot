import { mount } from '@vue/test-utils';
import ToolPicker from '../ToolPicker.vue';

vi.mock('vue-i18n', () => ({
  useI18n: () => ({ t: key => key, te: () => false }),
}));

const tools = [
  {
    name: 'list_conversations',
    title: 'List',
    description: 'Lists',
    read_only: true,
  },
  {
    name: 'get_summary',
    title: 'Summary',
    description: 'Sums',
    read_only: true,
  },
  {
    name: 'add_private_note',
    title: 'Note',
    description: 'Notes',
    read_only: false,
  },
  {
    name: 'reply_to_conversation',
    title: 'Reply',
    description: 'Replies',
    read_only: false,
    reaches_customers: true,
  },
];

let wrapper;

const mountPicker = selected =>
  mount(ToolPicker, {
    props: {
      tools,
      modelValue: selected,
      'onUpdate:modelValue': value => wrapper.setProps({ modelValue: value }),
    },
    global: { mocks: { $t: key => key } },
  });

const sections = () => wrapper.findAll('section');
const groupCheckbox = index => sections()[index].find('input[type="checkbox"]');

describe('ToolPicker', () => {
  it('selects and clears a whole group', async () => {
    wrapper = mountPicker(['list_conversations']);

    await groupCheckbox(1).setValue(true);
    expect(wrapper.props('modelValue')).toEqual([
      'list_conversations',
      'add_private_note',
      'reply_to_conversation',
    ]);

    await groupCheckbox(1).setValue(false);
    expect(wrapper.props('modelValue')).toEqual(['list_conversations']);
  });

  it('selects and clears every tool from the top control', async () => {
    wrapper = mountPicker(['list_conversations']);
    const allToolsCheckbox = wrapper.find('input[type="checkbox"]');

    await allToolsCheckbox.setValue(true);
    expect(wrapper.props('modelValue')).toHaveLength(tools.length);

    await allToolsCheckbox.setValue(false);
    expect(wrapper.props('modelValue')).toEqual([]);
  });

  it('marks a partly selected group', () => {
    wrapper = mountPicker(['list_conversations']);

    expect(groupCheckbox(0).element.indeterminate).toBe(true);
    expect(groupCheckbox(1).element.indeterminate).toBe(false);
    expect(groupCheckbox(1).element.checked).toBe(false);
  });

  it('tags the tools that reach customers', () => {
    wrapper = mountPicker([]);

    const tags = wrapper
      .findAll('span')
      .filter(span => span.text() === 'MCP_TOKENS.CREATE.REACHES_CUSTOMERS');
    expect(tags).toHaveLength(1);
  });
});
