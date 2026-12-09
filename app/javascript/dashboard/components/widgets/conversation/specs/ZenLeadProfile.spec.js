import { flushPromises, mount } from '@vue/test-utils';
import { createStore } from 'vuex';
import { useAlert } from 'dashboard/composables';
import ZenLeadProfile from '../ZenLeadProfile.vue';

vi.mock('vue-i18n', () => ({
  useI18n: () => ({
    t: (key, params) => (params ? `${key} ${JSON.stringify(params)}` : key),
  }),
}));

vi.mock('dashboard/composables', () => ({
  useAlert: vi.fn(),
}));

describe('ZenLeadProfile', () => {
  const mountProfile = customAttributes =>
    mount(ZenLeadProfile, { props: { customAttributes } });

  const detailLabels = wrapper => wrapper.findAll('dt').map(dt => dt.text());

  it('shows how sure the match is and what ZenLead found', () => {
    const wrapper = mountProfile({
      company: 'Forge Inc',
      zenlead_match: 'Likely',
      zenlead_confidence: 75,
      zenlead_title: 'VP Marketing',
      zenlead_seniority: '',
      zenlead_company: 'Forge',
      zenlead_location: 'Austin, TX',
      zenlead_linkedin: 'https://www.linkedin.com/in/kimlee/',
      zenlead_customer_check: '',
    });

    expect(wrapper.find('[data-test-id="zenlead-match"]').text()).toBe(
      'CONVERSATION_SIDEBAR.ZENLEAD.MATCH_WITH_CONFIDENCE {"match":"CONVERSATION_SIDEBAR.ZENLEAD.MATCH.LIKELY","confidence":"75"}'
    );
    expect(
      wrapper.find('[data-test-id="zenlead-customer-check"]').exists()
    ).toBe(false);
    expect(detailLabels(wrapper)).toEqual([
      'CONVERSATION_SIDEBAR.ZENLEAD.FIELDS.TITLE',
      'CONVERSATION_SIDEBAR.ZENLEAD.FIELDS.COMPANY',
      'CONVERSATION_SIDEBAR.ZENLEAD.FIELDS.LOCATION',
      'CONVERSATION_SIDEBAR.ZENLEAD.FIELDS.LINKEDIN',
    ]);
    expect(wrapper.findAll('dd').map(dd => dd.text())).toEqual([
      'VP Marketing',
      'Forge',
      'Austin, TX',
      'linkedin.com/in/kimlee',
    ]);

    const link = wrapper.find('a');
    expect(link.attributes('href')).toBe('https://www.linkedin.com/in/kimlee/');
    expect(link.attributes('target')).toBe('_blank');
    expect(link.attributes('rel')).toBe('noopener noreferrer');
  });

  it("shows the customer's answer about the profile", () => {
    const wrapper = mountProfile({
      zenlead_match: 'Matched',
      zenlead_title: 'Head of Events',
      zenlead_customer_check: 'Corrected',
    });

    expect(wrapper.find('[data-test-id="zenlead-match"]').text()).toBe(
      'CONVERSATION_SIDEBAR.ZENLEAD.MATCH.MATCHED'
    );
    expect(wrapper.find('[data-test-id="zenlead-customer-check"]').text()).toBe(
      'CONVERSATION_SIDEBAR.ZENLEAD.CUSTOMER_CHECK.CORRECTED'
    );
  });

  it('shows what ZenLead found for an unsure match, asking to check it', () => {
    const wrapper = mountProfile({
      zenlead_match: 'Unsure',
      zenlead_confidence: 50,
      zenlead_company: 'Forge',
      zenlead_website: 'https://forge.com',
    });

    expect(wrapper.find('[data-test-id="zenlead-unsure-hint"]').text()).toBe(
      'CONVERSATION_SIDEBAR.ZENLEAD.UNSURE_HINT'
    );
    expect(wrapper.findAll('dd').map(dd => dd.text())).toEqual([
      'Forge',
      'forge.com',
    ]);
  });

  it('asks to check only an unsure match', () => {
    const wrapper = mountProfile({
      zenlead_match: 'Likely',
      zenlead_company: 'Forge',
    });

    expect(wrapper.find('[data-test-id="zenlead-unsure-hint"]').exists()).toBe(
      false
    );
  });

  it('opens only web links', () => {
    // eslint-disable-next-line no-script-url -- the link the section must not open
    const scriptLink = 'javascript:alert(1)';
    const wrapper = mountProfile({
      zenlead_match: 'Likely',
      zenlead_website: scriptLink,
    });

    expect(wrapper.find('a').exists()).toBe(false);
    expect(wrapper.find('dd').text()).toBe(scriptLink);
  });

  it.each([
    [{ zenlead_match: 'Not found' }, 'NOT_FOUND'],
    [{ zenlead_match: 'Unsure', zenlead_confidence: 40 }, 'UNSURE'],
    [
      { zenlead_match: 'Matched', zenlead_customer_check: 'Not them' },
      'NOT_THEM',
    ],
  ])('says why there are no details for %j', (customAttributes, reason) => {
    const wrapper = mountProfile(customAttributes);

    expect(wrapper.find('dl').exists()).toBe(false);
    expect(wrapper.find('[data-test-id="zenlead-empty"]').text()).toBe(
      `CONVERSATION_SIDEBAR.ZENLEAD.EMPTY.${reason}`
    );
  });

  it('shows a match value it does not know as it is', () => {
    const wrapper = mountProfile({ zenlead_match: 'Partial' });

    expect(wrapper.find('[data-test-id="zenlead-match"]').text()).toBe(
      'Partial'
    );
  });

  describe('editing', () => {
    const NOW = new Date('2026-12-09T10:00:00.000Z');
    const PERSON_ID = '5f0c6a3e-9b1d-4c2a-8e7f-1a2b3c4d5e6f';
    let updateContact;

    beforeEach(() => {
      vi.useFakeTimers({ toFake: ['Date'] });
      vi.setSystemTime(NOW);
      useAlert.mockClear();
      updateContact = vi.fn();
    });

    afterEach(() => {
      vi.useRealTimers();
    });

    const mountEditable = (customAttributes, { contactId = 42 } = {}) => {
      const store = createStore({
        getters: {
          getCurrentUser: () => ({
            name: 'Priya Shah',
            email: 'priya@example.com',
          }),
        },
        modules: {
          contacts: {
            namespaced: true,
            actions: { update: updateContact },
          },
        },
      });
      return mount(ZenLeadProfile, {
        props: { customAttributes, contactId },
        global: { plugins: [store] },
      });
    };

    const profile = {
      zenlead_person_id: PERSON_ID,
      zenlead_match: 'Likely',
      zenlead_title: 'VP Marketing',
      zenlead_company: 'Forge',
      zenlead_website: 'https://forge.com',
    };

    const startEditing = async wrapper => {
      await wrapper.find('[data-test-id="zenlead-edit"]').trigger('click');
    };

    const submit = async wrapper => {
      await wrapper.find('form').trigger('submit');
      await flushPromises();
    };

    it("can't edit a profile the agent didn't write, or without the contact", () => {
      expect(
        mountEditable({ zenlead_match: 'Likely' })
          .find('[data-test-id="zenlead-edit"]')
          .exists()
      ).toBe(false);
      expect(
        mountEditable(profile, { contactId: null })
          .find('[data-test-id="zenlead-edit"]')
          .exists()
      ).toBe(false);
    });

    it('fills the form with the details shown', async () => {
      const wrapper = mountEditable(profile);
      await startEditing(wrapper);

      expect(wrapper.find('dl').exists()).toBe(false);
      expect(wrapper.find('[data-test-id="zenlead-edit"]').exists()).toBe(
        false
      );
      expect(wrapper.find('#zenlead-title').element.value).toBe('VP Marketing');
      expect(wrapper.find('#zenlead-company').element.value).toBe('Forge');
      expect(wrapper.find('#zenlead-seniority').element.value).toBe('');
      expect(wrapper.find('#zenlead-website').element.value).toBe(
        'https://forge.com'
      );
    });

    it('saves only the changed details, with who changed them and when', async () => {
      const wrapper = mountEditable(profile);
      await startEditing(wrapper);
      await wrapper.find('#zenlead-title').setValue('  Head of Events ');
      await wrapper.find('#zenlead-company').setValue('');
      await wrapper
        .find('#zenlead-linkedin')
        .setValue('linkedin.com/in/kimlee');
      await submit(wrapper);

      expect(updateContact).toHaveBeenCalledTimes(1);
      expect(updateContact.mock.calls[0][1]).toEqual({
        id: 42,
        customAttributes: {
          zenlead_title: 'Head of Events',
          zenlead_company: '',
          zenlead_linkedin: 'https://linkedin.com/in/kimlee',
          zenlead_edited_by: 'Priya Shah',
          zenlead_edited_at: NOW.toISOString(),
        },
      });
      expect(useAlert).toHaveBeenCalledWith(
        'CONVERSATION_SIDEBAR.ZENLEAD.SAVE_SUCCESS'
      );
      expect(wrapper.find('form').exists()).toBe(false);
    });

    it('closes without saving when nothing changed', async () => {
      const wrapper = mountEditable(profile);
      await startEditing(wrapper);
      await wrapper.find('#zenlead-title').setValue('VP Marketing ');
      await submit(wrapper);

      expect(updateContact).not.toHaveBeenCalled();
      expect(wrapper.find('form').exists()).toBe(false);
    });

    it('keeps the form open when the save fails', async () => {
      updateContact.mockRejectedValue(new Error('Network error'));
      const wrapper = mountEditable(profile);
      await startEditing(wrapper);
      await wrapper.find('#zenlead-title').setValue('Head of Events');
      await submit(wrapper);

      expect(useAlert).toHaveBeenCalledWith(
        'CONVERSATION_SIDEBAR.ZENLEAD.SAVE_ERROR'
      );
      expect(wrapper.find('#zenlead-title').element.value).toBe(
        'Head of Events'
      );
    });

    it('drops the changes on cancel', async () => {
      const wrapper = mountEditable(profile);
      await startEditing(wrapper);
      await wrapper.find('#zenlead-title').setValue('Head of Events');
      await wrapper.find('[data-test-id="zenlead-cancel"]').trigger('click');

      expect(updateContact).not.toHaveBeenCalled();
      expect(wrapper.find('dd').text()).toBe('VP Marketing');

      await startEditing(wrapper);
      expect(wrapper.find('#zenlead-title').element.value).toBe('VP Marketing');
    });

    it('shows who last edited the details', () => {
      const wrapper = mountEditable({
        ...profile,
        zenlead_edited_by: 'Priya Shah',
        zenlead_edited_at: '2026-12-09T09:55:00.000Z',
      });

      expect(wrapper.find('[data-test-id="zenlead-edited-by"]').text()).toBe(
        'CONVERSATION_SIDEBAR.ZENLEAD.EDITED_BY {"name":"Priya Shah","time":"5 minutes ago"}'
      );
    });

    it('shows no editor for a profile nobody edited', () => {
      const wrapper = mountEditable({
        ...profile,
        zenlead_edited_by: '',
        zenlead_edited_at: '',
      });

      expect(wrapper.find('[data-test-id="zenlead-edited-by"]').exists()).toBe(
        false
      );
    });
  });
});
