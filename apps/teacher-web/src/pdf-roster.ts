import { PDFDocument, PDFTextField } from 'pdf-lib';
import { LIMITS, type RosterRow } from '../../../supabase/functions/_shared/contracts.ts';
import { PDF_COLUMNS, pdfFieldName } from './pdf-fields.ts';

export async function readPdfRoster(bytes: ArrayBuffer) {
  const pdf = await PDFDocument.load(bytes, { updateMetadata: false, throwOnInvalidObject: true });
  const fields = pdf.getForm().getFields();
  if (fields.length !== LIMITS.rows * PDF_COLUMNS.length) throw new Error('Unexpected PDF fields');
  const form = new Map(fields.map(field => [field.getName(), field]));
  const rows: RosterRow[] = [];
  const sourceRows: number[] = [];

  for (let row = 1; row <= LIMITS.rows; row++) {
    const values = PDF_COLUMNS.map(column => {
      const field = form.get(pdfFieldName(row, column));
      if (!(field instanceof PDFTextField)) throw new Error('Unexpected PDF field');
      return (field.getText() ?? '').trim();
    });
    if (values.every(value => !value)) continue;
    const [username, first_name, last_name] = values;
    rows.push({ username, first_name, last_name });
    sourceRows.push(row);
  }
  return { rows, sourceRows };
}
