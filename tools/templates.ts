import { Document, Packer, Paragraph, Table, TableCell, TableRow, TextRun, WidthType } from 'docx';
import { mkdir, writeFile } from 'node:fs/promises';
import { resolve } from 'node:path';
const directory = resolve('apps/teacher-web/public/templates');
await mkdir(directory, { recursive: true });
await writeFile(resolve(directory, 'student-roster.csv'), 'username,first_name,last_name\r\nexample.ana,Ana,Santos\r\nexample.luis,Luis,Reyes\r\n');
const table = new Table({ width: { size: 100, type: WidthType.PERCENTAGE }, rows:
  [['username','first_name','last_name'], ['example.ana','Ana','Santos'], ['example.luis','Luis','Reyes']].map((row, i) => new TableRow({ children:
    row.map(text => new TableCell({ children: [new Paragraph({ children: [new TextRun({ text, bold: i === 0 })] })] })) })) });
const document = new Document({ creator: 'Laro’t Wika', title: 'Student account roster', sections: [{ children: [
  new Paragraph({ text: 'Laro’t Wika · Student account roster', heading: 'Heading1' }),
  new Paragraph('Replace the fictional sample rows with your students. Keep one table and the exact three headers. Select the destination class in the portal.'),
  new Paragraph('Use 3–32 letters, numbers, dots, underscores or hyphens for each unique username. Passwords are generated; do not add password columns. Maximum 100 students per import.'), table,
] }] });
await writeFile(resolve(directory, 'student-roster.docx'), await Packer.toBuffer(document));
console.log('Created the CSV and DOCX roster templates (fictional samples).');
