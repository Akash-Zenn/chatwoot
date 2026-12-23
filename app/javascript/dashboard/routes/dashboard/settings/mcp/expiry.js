// How long a new MCP token lasts. "custom" takes a date from the admin; "never" has no end.
export const EXPIRY_CHOICES = {
  DAYS_7: '7',
  DAYS_30: '30',
  DAYS_90: '90',
  CUSTOM: 'custom',
  NEVER: 'never',
};

const DAY_MS = 24 * 60 * 60 * 1000;

// The expires_at to send for a choice: an ISO 8601 time, or null for never. A custom date
// lasts until the end of that day in the admin's time zone. Returns undefined when a custom
// date is missing or not in the future.
export const expiresAtFor = (choice, customDate, now = new Date()) => {
  if (choice === EXPIRY_CHOICES.NEVER) return null;
  if (choice !== EXPIRY_CHOICES.CUSTOM) {
    return new Date(now.getTime() + Number(choice) * DAY_MS).toISOString();
  }
  if (!customDate) return undefined;

  const endOfDay = new Date(`${customDate}T23:59:59`);
  if (Number.isNaN(endOfDay.getTime()) || endOfDay <= now) return undefined;
  return endOfDay.toISOString();
};
