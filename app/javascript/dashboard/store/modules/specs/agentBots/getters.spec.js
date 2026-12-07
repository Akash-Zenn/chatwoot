import { getters } from '../../agentBots';
import { agentBotRecords } from './fixtures';

describe('#getters', () => {
  it('getBots', () => {
    const state = { records: agentBotRecords };
    expect(getters.getBots(state)).toEqual(agentBotRecords);
  });

  it('getBot', () => {
    const state = { records: agentBotRecords };
    expect(getters.getBot(state)(11)).toEqual(agentBotRecords[0]);
  });

  it('getAgentBotIdForInbox', () => {
    const state = { agentBotInbox: { 3: 11 } };
    expect(getters.getAgentBotIdForInbox(state)('3')).toBe(11);
    expect(getters.getAgentBotIdForInbox(state)(4)).toBeUndefined();
  });

  it('getUIFlags', () => {
    const state = {
      uiFlags: {
        isFetching: true,
        isCreating: false,
        isUpdating: false,
        isDeleting: false,
      },
    };
    expect(getters.getUIFlags(state)).toEqual({
      isFetching: true,
      isCreating: false,
      isUpdating: false,
      isDeleting: false,
    });
  });
});
