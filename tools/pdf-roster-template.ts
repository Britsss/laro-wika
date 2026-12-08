import { writeFile } from 'node:fs/promises';
import { createPdfRosterTemplate } from '../apps/teacher-web/src/pdf-template.ts';

await writeFile('apps/teacher-web/templates/student-roster.pdf', await createPdfRosterTemplate());
