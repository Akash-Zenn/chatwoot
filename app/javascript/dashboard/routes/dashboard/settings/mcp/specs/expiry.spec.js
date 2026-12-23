import { EXPIRY_CHOICES, expiresAtFor } from '../expiry';

describe('expiresAtFor', () => {
  const now = new Date('2026-12-23T10:00:00Z');

  it('adds the chosen number of days', () => {
    expect(expiresAtFor(EXPIRY_CHOICES.DAYS_30, '', now)).toBe(
      '2027-01-22T10:00:00.000Z'
    );
  });

  it('has no expiry for never', () => {
    expect(expiresAtFor(EXPIRY_CHOICES.NEVER, '', now)).toBeNull();
  });

  it('lasts until the end of a custom day', () => {
    const expiresAt = new Date(
      expiresAtFor(EXPIRY_CHOICES.CUSTOM, '2027-03-01', now)
    );

    expect(expiresAt.getDate()).toBe(1);
    expect(expiresAt.getHours()).toBe(23);
    expect(expiresAt.getMinutes()).toBe(59);
  });

  it('refuses a missing or past custom date', () => {
    expect(expiresAtFor(EXPIRY_CHOICES.CUSTOM, '', now)).toBeUndefined();
    expect(
      expiresAtFor(EXPIRY_CHOICES.CUSTOM, '2026-01-01', now)
    ).toBeUndefined();
  });
});
