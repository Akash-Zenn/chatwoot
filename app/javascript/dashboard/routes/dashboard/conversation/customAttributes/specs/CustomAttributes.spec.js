import { ref } from 'vue';
import { shallowMount } from '@vue/test-utils';
import Draggable from 'vuedraggable';
import CustomAttributes from '../CustomAttributes.vue';

const definitions = [
  { id: 1, attribute_key: 'company', attribute_model: 'contact_attribute' },
  { id: 2, attribute_key: 'first_site', attribute_model: 'contact_attribute' },
  {
    id: 3,
    attribute_key: 'zenlead_match',
    attribute_model: 'contact_attribute',
  },
  {
    id: 4,
    attribute_key: 'zenlead_title',
    attribute_model: 'contact_attribute',
  },
];

vi.mock('dashboard/composables/store', () => ({
  useStore: () => ({ dispatch: vi.fn() }),
  useStoreGetters: () => ({
    getSelectedChat: ref({ id: 9, meta: { sender: { id: 5 } } }),
    'attributes/getAttributesByModel': ref(model =>
      definitions.filter(definition => definition.attribute_model === model)
    ),
    'contacts/getContact': ref(() => ({
      id: 5,
      custom_attributes: { company: 'Forge', zenlead_match: 'Likely' },
    })),
  }),
}));

vi.mock('dashboard/composables/useUISettings', () => ({
  useUISettings: () => ({ uiSettings: ref({}), updateUISettings: vi.fn() }),
}));

vi.mock('dashboard/composables/useAdmin', () => ({
  useAdmin: () => ({ isAdmin: ref(false) }),
}));

vi.mock('dashboard/composables', () => ({ useAlert: vi.fn() }));

vi.mock('vue-router', () => ({ useRoute: () => ({ params: {} }) }));

vi.mock('vue-i18n', () => ({ useI18n: () => ({ t: key => key }) }));

describe('CustomAttributes', () => {
  const shownKeys = attributeFrom => {
    const wrapper = shallowMount(CustomAttributes, {
      props: { attributeType: 'contact_attribute', attributeFrom },
      global: { stubs: { 'router-link': true } },
    });
    return wrapper
      .findComponent(Draggable)
      .props('list')
      .map(element => element.key);
  };

  it("leaves ZenLead's attributes to the conversation sidebar's ZenLead section", () => {
    expect(shownKeys('conversation_contact_panel')).toEqual([
      'company',
      'first_site',
    ]);
  });

  it("shows ZenLead's attributes everywhere else", () => {
    expect(shownKeys('contact_page')).toEqual([
      'company',
      'first_site',
      'zenlead_match',
      'zenlead_title',
    ]);
  });
});
