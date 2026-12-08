export type RosterRow = { username: string; first_name: string; last_name: string };
export type RowIssue = { row: number; field: string; message: string };
export type ClassRecord = { id: string; name: string; active: boolean; code: string };
export type Student = RosterRow & { id: string; class_id: string; status: string; must_change_password: boolean; enrollment_confirmed: boolean };
export type Batch = {
  id: string; class_id: string; state: string; total: number; completed: number;
  failed: number; credentials_available: boolean;
  students: Array<{ username: string; status: string; error: string | null }>;
};
export class AppError extends Error {
  constructor(public status: number, public code: string, message: string) { super(message); }
}
export const LIMITS = { rows: 100, fileBytes: 2 * 1024 * 1024, docxExpandedBytes: 8 * 1024 * 1024 };
export function normalizeUsername(value: string): string { return value.trim().toLowerCase(); }
export function validateRoster(input: unknown): { rows: RosterRow[]; issues: RowIssue[] } {
  if (!Array.isArray(input) || input.length < 1 || input.length > LIMITS.rows)
    throw new AppError(400, 'invalid_roster', `Upload 1–${LIMITS.rows} students at a time.`);
  const issues: RowIssue[] = [], seen = new Set<string>();
  const rows = input.map((item: unknown, i) => {
    const raw = item && typeof item === 'object' ? item as Record<string, unknown> : {};
    const row: RosterRow = { username: '', first_name: '', last_name: '' };
    for (const field of ['username', 'first_name', 'last_name'] as const) {
      row[field] = typeof raw[field] === 'string' ? (raw[field] as string).trim() : '';
      if (!row[field] || row[field].length > (field === 'username' ? 32 : 80) || /[\u0000-\u001f\u007f]/.test(row[field]))
        issues.push({ row: i + 2, field, message: `${field} is required and must fit its length limit.` });
    }
    if (!/^[A-Za-z0-9][A-Za-z0-9_.-]{2,31}$/.test(row.username))
      issues.push({ row: i + 2, field: 'username', message: 'Use 3–32 letters, numbers, dots, underscores or hyphens; start with a letter or number.' });
    const key = normalizeUsername(row.username);
    if (seen.has(key)) issues.push({ row: i + 2, field: 'username', message: 'This username appears more than once in the file.' });
    seen.add(key);
    return row;
  });
  return { rows, issues };
}
export function assertPassword(password: unknown): asserts password is string {
  let message = '';
  if (typeof password !== 'string' || [...password].length < 8) message = 'Gumamit ng hindi bababa sa 8 karakter.';
  else if (new TextEncoder().encode(password).length > 72) message = 'Hanggang 72 byte lang ang password.';
  else if (!/[A-Z]/.test(password)) message = 'Magdagdag ng malaking titik (A–Z).';
  else if (!/[a-z]/.test(password)) message = 'Magdagdag ng maliit na titik (a–z).';
  else if (!/[0-9]/.test(password)) message = 'Magdagdag ng isang numero (0–9).';
  else if (!/[\x21-\x2f\x3a-\x40\x5b-\x60\x7b-\x7e]/.test(password)) message = 'Magdagdag ng simbolo gaya ng ! o #.';
  if (message) throw new AppError(400, 'invalid_password', message);
}
export function requireUuid(value: unknown): string {
  if (typeof value !== 'string' || !/^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(value))
    throw new AppError(400, 'invalid_id', 'Invalid request identifier.');
  return value;
}
export async function digest(value: string): Promise<string> {
  const bytes = await crypto.subtle.digest('SHA-256', new TextEncoder().encode(value));
  return [...new Uint8Array(bytes)].map(x => x.toString(16).padStart(2, '0')).join('');
}
export async function temporaryPassword(secret: string, id: string, version = 1, format = 2): Promise<string> {
  if (secret.length < 32) throw new Error('ROSTER_PASSWORD_SECRET must contain at least 32 random characters.');
  if (format !== 1 && format !== 2) throw new Error('Unsupported temporary password format.');
  const key = await crypto.subtle.importKey('raw', new TextEncoder().encode(secret), { name: 'HMAC', hash: 'SHA-256' }, false, ['sign']);
  if (format === 1) {
    const bytes = new Uint8Array(await crypto.subtle.sign('HMAC', key, new TextEncoder().encode(`student:${id}:${version}`)));
    return 'Lw!' + [...bytes.slice(0, 18)].map(x => x.toString(16).padStart(2, '0')).join('');
  }
  const alphabet = 'ABCDEFGHJKMNPQRSTUVWXYZabcdefghjkmnpqrstuvwxyz23456789!@#$';
  const ceiling = Math.floor(256 / alphabet.length) * alphabet.length;
  let candidate = '';
  // Rejection sampling avoids modulo bias; reject whole candidates missing a category.
  // The counter extends the deterministic stream without reusing legacy HMAC inputs.
  for (let counter = 0; ; counter++) {
    const bytes = new Uint8Array(await crypto.subtle.sign('HMAC', key,
      new TextEncoder().encode(`student:temporary-password:format-2:${id}:${version}:${counter}`)));
    for (const byte of bytes) {
      if (byte >= ceiling) continue;
      candidate += alphabet[byte % alphabet.length];
      if (candidate.length === 12) {
        if (/[A-Z]/.test(candidate) && /[a-z]/.test(candidate) && /[2-9]/.test(candidate) && /[!@#$]/.test(candidate)) return candidate;
        candidate = '';
      }
    }
  }
}
export function studentEmail(accountId: string): string { return `${accountId}@students.larowika.invalid`; }
