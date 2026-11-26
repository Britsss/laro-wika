import { mkdir,writeFile } from 'node:fs/promises';
import { MODE_FIXTURES } from '../tests/mode-fixtures.ts';
import { STARTER_LESSONS } from '../supabase/functions/_shared/starter-library.ts';
await mkdir('output/grade6',{recursive:true});
const lines=['# Filipino 6 — teacher review packet','','**Draft only. Not approved for classroom publication.**','','Verify each proposed quarter/skill against the school’s current official Grade 6 guide. The online source index was located; exact competency codes and quarter mapping still need teacher verification. No alignment approval is implied.','','Review language, difficulty, factual accuracy, accepted variants, explanations, accessibility and copyright. Record reviewer, date, exact guide edition/page/competency and requested corrections for each lesson.',''];
for(const l of STARTER_LESSONS){
 lines.push(`## ${l.id}: ${l.content.title}`,'',`Proposed quarter: ${l.quarter} · Grade ${l.grade}`,`Proposed skill: ${l.competency}`,`Source index: ${l.curriculum_source}`,`Provenance: ${l.license}`,'','Reviewer: __________  Date: __________','Official competency/page: __________','Decision: approve / revise / reject','','### Reading','',...l.content.pages.map(x=>x.text),'');
 for(const a of l.content.activities!){lines.push(`### ${a.title} (${a.mode})`,'',a.instructions,'');for(const i of a.items) lines.push(i.prompt,JSON.stringify(i,null,2),'');}
 lines.push('Feedback and corrections: __________','');
}
await writeFile('output/grade6/teacher-review.md',lines.join('\n'));
await writeFile('output/grade6/lesson-drafts.json',JSON.stringify(STARTER_LESSONS,null,2));
await writeFile('output/grade6/native-test-content.json',JSON.stringify({...MODE_FIXTURES[0].content,title:'Fictional eight-mode verification',activities:MODE_FIXTURES.flatMap(x=>x.content.activities!)}));
console.log('Wrote four lesson drafts, teacher review packet and source-only QA content under output/grade6/.');
