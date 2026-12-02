import Papa from 'papaparse';
import JSZip from 'jszip';
import { AppError, LIMITS, validateRoster, type RosterRow } from '../../../supabase/functions/_shared/contracts.ts';

const HEADERS = ['username', 'first_name', 'last_name'];
function tableToRows(table: string[][]): RosterRow[] {
  const headers = table.shift()?.map(x => x.trim().replace(/^\uFEFF/, '').toLowerCase());
  if (!headers || headers.length !== 3 || new Set(headers).size !== 3 || HEADERS.some(x => !headers.includes(x)))
    throw new AppError(400, 'headers', 'Use the template headers: username, first_name, last_name.');
  return table.filter(row => row.some(x => x.trim())).map(row => {
    if (row.length !== headers.length) throw new AppError(400, 'columns', 'Every student row must have exactly three columns.');
    return Object.fromEntries(headers.map((key, i) => [key, row[i]])) as RosterRow;
  });
}
export function parseCsv(text: string): RosterRow[] {
  const parsed = Papa.parse<string[]>(text, { skipEmptyLines: 'greedy' });
  if (parsed.errors.length) throw new AppError(400, 'csv', 'The CSV contains an invalid quote or row. Please use the template.');
  return tableToRows(parsed.data);
}
export async function parseDocx(bytes: ArrayBuffer, parseXml: (xml: string) => Document = xml => new DOMParser().parseFromString(xml, 'application/xml')): Promise<RosterRow[]> {
  const zip = await JSZip.loadAsync(bytes, { checkCRC32: false });
  // Check central-directory sizes before decompression, including unused entries.
  const entries = Object.values(zip.files);
  const total = entries.reduce((sum, entry) => sum + Number((entry as unknown as { _data?: { uncompressedSize: number } })._data?.uncompressedSize ?? 0), 0);
  if (entries.length > 200 || total > LIMITS.docxExpandedBytes) throw new AppError(400, 'docx_size', 'This DOCX is too large. Use the plain roster template.');
  if (zip.file('word/vbaProject.bin') || !zip.file('[Content_Types].xml')) throw new AppError(400, 'docx', 'Use a normal DOCX file without macros.');
  const part = zip.file('word/document.xml');
  if (!part) throw new AppError(400, 'docx', 'The DOCX does not contain a document.');
  const xmlBytes = await new Promise<Uint8Array>((resolve, reject) => {
    const chunks: Uint8Array[] = []; let bytes = 0;
    type Stream = { on(event: string, callback: (...args: any[]) => void): Stream; pause(): Stream; resume(): Stream };
    const stream = (part as unknown as { internalStream(type: string): Stream }).internalStream('uint8array');
    stream.on('data', (chunk: Uint8Array) => {
      bytes += chunk.length;
      if (bytes > 1024 * 1024) { stream.pause(); reject(new AppError(400, 'docx_size', 'The roster table is too large. Use the plain template.')); return; }
      chunks.push(chunk);
    }).on('error', reject).on('end', () => {
      const result = new Uint8Array(bytes); let at = 0;
      for (const chunk of chunks) { result.set(chunk, at); at += chunk.length; }
      resolve(result);
    }).resume();
  });
  const xml = new TextDecoder().decode(xmlBytes);
  if (/<!DOCTYPE|<!ENTITY/i.test(xml)) throw new AppError(400, 'docx', 'This document contains unsupported XML declarations.');
  const document = parseXml(xml);
  if (document.getElementsByTagName('parsererror').length) throw new AppError(400, 'docx', 'The DOCX table could not be read.');
  const tables = [...document.getElementsByTagNameNS('*', 'tbl')];
  if (tables.length !== 1) throw new AppError(400, 'docx_table', 'Use one student table from the DOCX template.');
  const table = [...tables[0].children].filter(x => x.localName === 'tr').map(tr =>
    [...tr.children].filter(x => x.localName === 'tc').map(tc => {
      if (tc.getElementsByTagNameNS('*', 'gridSpan').length || tc.getElementsByTagNameNS('*', 'vMerge').length)
        throw new AppError(400, 'docx_merge', 'Merged cells are not supported. Use the template table.');
      return [...tc.getElementsByTagNameNS('*', 'p')].map(p => [...p.getElementsByTagNameNS('*', 't')].map(t => t.textContent ?? '').join('')).join(' ').trim();
    }));
  return tableToRows(table);
}
async function parsePdf(file: File): Promise<{ rows: RosterRow[]; sourceRows: number[] }> {
  const bytes = await file.arrayBuffer();
  const worker = new Worker(new URL('./pdf-roster.worker.ts', import.meta.url), { type: 'module' });
  const invalid = new AppError(400, 'pdf', 'Download the fillable roster PDF, enter your students, and save the filled form before uploading. You can also use the CSV template.');
  let timeout: ReturnType<typeof setTimeout> | undefined;
  try {
    return await new Promise((resolve, reject) => {
      timeout = setTimeout(() => reject(invalid), 8000);
      worker.onmessage = ({ data }) => data ? resolve(data) : reject(invalid);
      worker.onerror = () => reject(invalid);
      worker.postMessage(bytes, [bytes]);
    });
  } finally {
    clearTimeout(timeout);
    worker.terminate();
  }
}

export async function parseRoster(file: File) {
  if (file.size > LIMITS.fileBytes) throw new AppError(400, 'size', 'Choose a file up to 2 MB.');
  const extension = file.name.split('.').at(-1)?.toLowerCase();
  if (extension === 'pdf') {
    const { rows, sourceRows } = await parsePdf(file);
    if (!rows.length) throw new AppError(400, 'pdf_empty', 'This PDF has no saved student entries. Fill in the form and save a copy before uploading.');
    return { ...validateRoster(rows), sourceRows };
  }
  if (extension !== 'csv' && extension !== 'docx') throw new AppError(400, 'format', 'Choose a CSV, Word DOCX, or fillable roster PDF.');
  const rows = extension === 'csv' ? parseCsv(await file.text()) : await parseDocx(await file.arrayBuffer());
  return { ...validateRoster(rows), sourceRows: rows.map((_, i) => i + 2) };
}
export function credentialsCsv(rows: Array<{ username: string; temporary_password: string }>) {
  // Formula-prefix protection for files opened in spreadsheet applications.
  const safe = (value: string) => /^[=+@\-\t\r]/.test(value) ? `'${value}` : value;
  return Papa.unparse(rows.map(row => ({ username: safe(row.username), temporary_password: safe(row.temporary_password) })));
}
