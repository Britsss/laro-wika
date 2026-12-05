import { AppError } from './contracts.ts';

export const MODES = ['multiple_choice','matching','drag_match','flashcard','story','time_attack','typing','typed_answer','spoken_answer'] as const;
export type ActivityMode = typeof MODES[number];
export type Activity = { id: string; mode: ActivityMode; title: string; instructions: string; scored?: true; items: ActivityItem[] };
export type ActivityItem = { id: string; prompt: string; explanation: string; [key: string]: any };
export type ActivityAttempt = { id:string; student_id:string; lesson_id:string; activity_id:string; mode:ActivityMode; kind:'assessment'|'practice'; answers:Array<Record<string,unknown>>; complete:boolean; score:number|null; total:number; state:'active'|'paused'|'feedback'|'complete'; deadline:string|null; remaining_ms:number; voice_retry_index?:number|null };
export type ActivityReceipt = { activity_attempt:ActivityAttempt; new_achievements:Array<Record<string,unknown>>; server_time:string; voice_retry?:true };
const invalid = () => new AppError(400, 'activity_invalid', 'Suriin ang uri, tanong, sagot at paliwanag ng laro.');
export function activityText(v: unknown, max = 1500, required = true): string {
  if (typeof v !== 'string' || v.length > max || (required && !v.trim()) || /[\u0000-\u0008\u000b\u000c\u000e-\u001f\u007f]/.test(v)) throw invalid();
  return v.trim();
}
function id(v: unknown): string { if (typeof v !== 'string' || !/^[a-z][a-z0-9_-]{0,63}$/.test(v)) throw invalid(); return v; }
function list(v: unknown, min = 1, max = 20): any[] { if (!Array.isArray(v) || v.length < min || v.length > max) throw invalid(); return v; }
function unique(v: string[]) { if (new Set(v).size !== v.length) throw invalid(); }
function entries(v: unknown, min = 2, max = 12): Array<{id: string; text: string}> {
  const rows = list(v,min,max).map(x => ({id:id(x?.id),text:activityText(x?.text,500)})); unique(rows.map(x=>x.id)); return rows;
}
export function validateActivities(raw: unknown, publishing = false): Activity[] {
  const modes = new Set<string>(), ids = new Set<string>();
  return list(raw,0,MODES.length).map(a => {
    if (!a || !MODES.includes(a.mode) || modes.has(a.mode) || ids.has(a.id)) throw invalid();
    modes.add(a.mode); ids.add(a.id);
    const historicallyPractice = a.mode === 'flashcard' || a.mode === 'typing';
    const scored = historicallyPractice && a.scored === true;
    if (publishing && historicallyPractice && !scored)
      throw new AppError(400, 'activity_invalid', 'Ihanda ang tamang sagot sa bawat gawain bago ilathala ang Balik-salita o Buo-pangungusap.');
    const itemIds = new Set<string>();
    const items = list(a.items).map(i => {
      const item: ActivityItem = {id:id(i?.id),prompt:activityText(i?.prompt,1000),explanation:activityText(i?.explanation,1500)};
      if (itemIds.has(item.id)) throw invalid(); itemIds.add(item.id);
      switch (a.mode as ActivityMode) {
        case 'multiple_choice': case 'story': case 'time_attack':
          item.choices = list(i.choices,3,5).map(x=>activityText(x,300)); unique(item.choices);
          if (!Number.isInteger(i.solution) || i.solution<0 || i.solution>=item.choices.length) throw invalid(); item.solution=i.solution;
          if (a.mode==='story') item.passage=activityText(i.passage,8000);
          break;
        case 'matching': case 'drag_match': {
          item.left=entries(i.left); item.right=entries(i.right,2,a.mode==='drag_match'?6:12);
          if (a.mode==='matching' && item.left.length!==item.right.length) throw invalid();
          if (!i.solution || typeof i.solution!=='object' || Array.isArray(i.solution) || Object.keys(i.solution).length!==item.left.length) throw invalid();
          item.solution={};
          for (const l of item.left) { const r=i.solution[l.id]; if (!item.right.some((x:any)=>x.id===r)) throw invalid(); item.solution[l.id]=r; }
          if (a.mode==='matching') unique(Object.values(item.solution));
          if(i.rationales!==undefined) {
            if(!i.rationales || typeof i.rationales!=='object' || Array.isArray(i.rationales) || Object.keys(i.rationales).length!==item.left.length) throw invalid();
            item.rationales=Object.fromEntries(item.left.map((x:any)=>[x.id,activityText(i.rationales[x.id],1500)]));
          }
          break;
        }
        case 'flashcard':
          item.example=activityText(i.example,1500);
          if (scored) {
            item.choices=list(i.choices,3,5).map(x=>activityText(x,300));
            unique(item.choices.map(normalizeWritten));
            if (!Number.isInteger(i.solution) || i.solution<0 || i.solution>=item.choices.length) throw invalid();
            item.solution=i.solution;
          } else item.meaning=activityText(i.meaning,1500);
          break;
        case 'typing': {
          item.tokens=entries(i.tokens,2,24); item.example=activityText(i.example,1500);
          const orders = (scored ? list(i.solution,1,10) : [i.solution]).map(order => {
            const tokens = list(order,item.tokens.length,item.tokens.length).map(id);
            unique(tokens);
            if (!tokens.every(token=>item.tokens.some((t:any)=>t.id===token))) throw invalid();
            return tokens;
          });
          unique(orders.map(order=>order.join(',')));
          item.solution = scored ? orders : orders[0];
          break;
        }
        case 'typed_answer': case 'spoken_answer':
          item.accepted=list(i.accepted,1,10).map(x=>activityText(x,300));
          unique(item.accepted.map(normalizeWritten)); item.hint=activityText(i.hint??'',500,false); break;
      }
      return item;
    });
    return {id:id(a.id),mode:a.mode,title:activityText(a.title,160),instructions:activityText(a.instructions,1500),items,...(scored ? {scored:true as const} : {})};
  });
}
// NFC retains Filipino letters/accents. Punctuation and diacritics are significant.
export function normalizeWritten(s: string): string { return s.normalize('NFC').trim().replace(/\s+/gu,' ').toLocaleLowerCase('fil-PH'); }
export function publicActivity(a: Activity) {
  return {...a,items:a.items.map(i=>{ const {solution,accepted,explanation,example,rationales,...publicItem}=i; return publicItem; })};
}
function normalizeVoice(s: string): string {
  return normalizeWritten(s).replace(/^\p{P}+|\p{P}+$/gu, '').trim();
}

function nearVoiceWord(answer: string, expected: string): boolean {
  if (!/^\p{L}[\p{L}\p{M}]*$/u.test(answer) || !/^\p{L}[\p{L}\p{M}]*$/u.test(expected)) return false;
  const segmenter = new Intl.Segmenter('fil-PH', { granularity: 'grapheme' });
  const parts = (word: string) => Array.from(segmenter.segment(word), entry => entry.segment);
  const a = parts(answer), b = parts(expected);
  if (Math.min(a.length, b.length) < 5 || Math.abs(a.length - b.length) > 1) return false;
  if (a.length !== b.length) {
    const [shorter, longer] = a.length < b.length ? [a, b] : [b, a];
    const gap = shorter.findIndex((part, index) => part !== longer[index]);
    return gap < 0 || shorter.slice(gap).every((part, index) => part === longer[gap + index + 1]);
  }
  const differences = a.map((part, index) => part === b[index] ? -1 : index).filter(index => index >= 0);
  if (differences.length === 1) return true;
  const [left, right] = differences;
  return differences.length === 2 && right === left + 1 && a[left] === b[right] && a[right] === b[left];
}

export function evaluateActivity(a: Activity, index: number, response: unknown, inputMethod?: unknown, kind: ActivityAttempt['kind'] = 'assessment') {
  if (inputMethod !== undefined && (inputMethod !== 'voice' || (a.mode !== 'typed_answer' && a.mode !== 'spoken_answer'))) throw invalid();
  const i=a.items[index]; if (!i) throw invalid();
  const base:any={item_id:i.id,response,explanation:i.explanation};
  switch(a.mode) {
    case 'multiple_choice': case 'story': case 'time_attack':
      if (a.mode==='time_attack' && response===null) return {...base,correct:false,solution:i.solution,timeout:true};
      if (!Number.isInteger(response) || Number(response)<0 || Number(response)>=i.choices.length) throw invalid();
      return {...base,correct:response===i.solution,solution:i.solution};
    case 'matching': case 'drag_match': {
      if (!response || typeof response!=='object' || Array.isArray(response) || Object.keys(response).length!==i.left.length) throw invalid();
      const r=response as Record<string,string>;
      if (!i.left.every((x:any)=>i.right.some((y:any)=>y.id===r[x.id]))) throw invalid();
      if (a.mode==='matching') unique(Object.values(r));
      const verdicts=i.left.map((x:any)=>({id:x.id,correct:r[x.id]===i.solution[x.id],solution:i.solution[x.id],explanation:i.rationales?.[x.id]??i.explanation}));
      return {...base,correct:verdicts.every((x:any)=>x.correct),correct_count:verdicts.filter((x:any)=>x.correct).length,total:verdicts.length,verdicts};
    }
    case 'flashcard':
      if (a.scored && kind === 'assessment') {
        if (!Number.isInteger(response) || Number(response)<0 || Number(response)>=i.choices.length) throw invalid();
        return {...base,correct:response===i.solution,solution:i.solution,meaning:i.choices[i.solution],example:i.example};
      }
      if (response!=='known' && response!=='review') throw invalid();
      return {...base,meaning:a.scored ? i.choices[i.solution] : i.meaning,example:i.example,rating:response};
    case 'typing': {
      const tokens=list(response,i.tokens.length,i.tokens.length).map(id); unique(tokens);
      if (!tokens.every(x=>i.tokens.some((t:any)=>t.id===x))) throw invalid();
      if (!a.scored || kind === 'practice') return {...base,example:i.example,practice:true};
      const words = (order: string[]) => normalizeWritten(order.map(token => i.tokens.find((t:any) => t.id === token).text).join(' '));
      const accepted = [...new Set<string>(i.solution.map((order: string[]) =>
        order.map(token => i.tokens.find((t:any) => t.id === token).text).join(' ')))];
      return {...base,correct:i.solution.some((order: string[]) => words(order) === words(tokens)),accepted,example:i.example};
    }
    case 'typed_answer': case 'spoken_answer': {
      const answer=activityText(response,300);
      if (inputMethod === 'voice') {
        const spoken = normalizeVoice(answer);
        if (!/[\p{L}\p{N}]/u.test(spoken)) throw invalid();
        const accepted = (i.accepted as string[]).map(normalizeVoice);
        const correct = accepted.includes(spoken) || accepted.some(expected => nearVoiceWord(spoken, expected));
        return {...base, correct, accepted:i.accepted, input_method:'voice'};
      }
      return {...base,correct:i.accepted.some((x:string)=>normalizeWritten(x)===normalizeWritten(answer)),accepted:i.accepted};
    }
  }
}
