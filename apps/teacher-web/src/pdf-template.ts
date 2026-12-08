import { PDFDocument, StandardFonts, rgb } from 'pdf-lib';
import { LIMITS } from '../../../supabase/functions/_shared/contracts.ts';
import { PDF_COLUMNS, pdfFieldName } from './pdf-fields.ts';

export async function createPdfRosterTemplate() {
  const pdf = await PDFDocument.create({ updateMetadata: false });
  pdf.setTitle('Laro’t Wika - Student roster');
  pdf.setCreator('Laro’t Wika');
  const form = pdf.getForm();
  const font = await pdf.embedFont(StandardFonts.Helvetica);
  const bold = await pdf.embedFont(StandardFonts.HelveticaBold);
  const green = rgb(0.14, 0.29, 0.22);
  const sage = rgb(0.91, 0.94, 0.87);
  const border = rgb(0.69, 0.76, 0.65);
  const white = rgb(1, 1, 1);
  const columnWidths = [171, 155, 155];
  const pageRows = 20;

  for (let start = 1; start <= LIMITS.rows; start += pageRows) {
    const page = pdf.addPage([595, 842]);
    page.drawRectangle({ x: 0, y: 0, width: 595, height: 842, color: rgb(0.98, 0.97, 0.93) });
    page.drawRectangle({ x: 36, y: 730, width: 523, height: 76, color: green });
    page.drawText('Laro’t Wika', { x: 51, y: 778, size: 13, font, color: sage });
    page.drawText('Student roster', { x: 51, y: 746, size: 24, font: bold, color: white });
    const instructions = [
      'Fill all three fields for each student. Leave unused rows blank.',
      'Usernames have 3-32 letters, numbers, dots, underscores or hyphens.',
      'Start usernames with a letter or number. Give each student a unique username.',
      'Save the filled PDF and upload that copy. Choose the class in the portal.',
    ];
    instructions.forEach((line, i) => page.drawText(line, { x: 38, y: 708 - i * 15, size: 10, font, color: green }));
    page.drawRectangle({ x: 36, y: 621, width: 523, height: 22, color: sage });
    page.drawText('Row', { x: 42, y: 628, size: 9, font: bold, color: green });
    let headerX = 74;
    for (const [i, label] of ['Username', 'First name', 'Last name'].entries()) {
      page.drawText(label, { x: headerX + 5, y: 628, size: 10, font: bold, color: green });
      headerX += columnWidths[i];
    }
    for (let row = start; row < Math.min(start + pageRows, LIMITS.rows + 1); row++) {
      const y = 596 - (row - start) * 27;
      page.drawText(String(row), { x: 44, y: y + 7, size: 10, font, color: green });
      let x = 74;
      for (const [i, column] of PDF_COLUMNS.entries()) {
        const field = form.createTextField(pdfFieldName(row, column));
        field.setMaxLength(i === 0 ? 32 : 80);
        field.addToPage(page, {
          x, y, width: columnWidths[i] - 6, height: 20,
          font, textColor: green, backgroundColor: white, borderColor: border, borderWidth: 1,
        });
        x += columnWidths[i];
      }
    }
    page.drawText(`Page ${Math.ceil(start / pageRows)} of ${Math.ceil(LIMITS.rows / pageRows)}`,
      { x: 38, y: 43, font, color: green, size: 10 });
  }

  return pdf.save();
}
