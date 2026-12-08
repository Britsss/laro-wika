import { AppError } from './contracts.ts';

export async function passwordCompromised(password: string, request = fetch): Promise<boolean> {
  const digest = await crypto.subtle.digest('SHA-1', new TextEncoder().encode(password));
  const hash = [...new Uint8Array(digest)].map(byte => byte.toString(16).padStart(2, '0')).join('').toUpperCase();
  try {
    const response = await request('https://api.pwnedpasswords.com/range/' + hash.slice(0, 5), {
      headers: { 'Add-Padding': 'true' },
      signal: AbortSignal.timeout(3000),
    });
    if (!response.ok) throw new Error();
    const rows = (await response.text()).trim().split(/\r?\n/);
    if (!rows.length || rows.some(row => !/^[A-F0-9]{35}:[0-9]+$/.test(row))) throw new Error();
    const suffix = hash.slice(5);
    return rows.some(row => row.slice(0, 35) === suffix && Number(row.slice(36)) > 0);
  } catch {
    throw new AppError(503, 'password_check_unavailable', 'Hindi masuri ang bagong password ngayon. Subukan muli mamaya.');
  }
}
