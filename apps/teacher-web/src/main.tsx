import React, { useEffect, useRef, useState } from 'react';
import { createRoot } from 'react-dom/client';
import { api, ApiError, configured, fixtureMode, signIn, signOut } from './api.ts';
import { credentialsCsv, parseRoster } from './roster.ts';
import type { Batch, ClassRecord, RosterRow, RowIssue, Student } from '../../../supabase/functions/_shared/contracts.ts';
import './style.css';
import './mobile.css';
import './pilot.css';
import './readability.css';

type Credential = { username: string; temporary_password: string };
function App() {
  const [teacher, setTeacher] = useState<{ id: string; display_name: string } | null>(null);
  const [email, setEmail] = useState(''), [password, setPassword] = useState('');
  const [classes, setClasses] = useState<ClassRecord[]>([]), [classId, setClassId] = useState('');
  const [newClass, setNewClass] = useState(''), [students, setStudents] = useState<Student[]>([]);
  const [rows, setRows] = useState<RosterRow[]>([]), [issues, setIssues] = useState<RowIssue[]>([]), [fileName, setFileName] = useState('');
  const [batch, setBatch] = useState<Batch | null>(null), [history, setHistory] = useState<Array<{ id: string; state: string; created_at: string }>>([]);
  const [credentials, setCredentials] = useState<Credential[]>([]), [busy, setBusy] = useState(''), [message, setMessage] = useState('');
  const [resetStudent, setResetStudent] = useState<Student | null>(null);
  const pendingId = useRef<string | null>(null), classOperation = useRef<{ id: string; name: string } | null>(null);
  const resetOperation = useRef<{ id: string; student: string } | null>(null), revision = useRef(0), input = useRef<HTMLInputElement>(null);
  const resetDialog = useRef<HTMLDialogElement>(null);
  useEffect(() => {
    if (resetStudent && resetDialog.current && !resetDialog.current.open) {
      resetDialog.current.showModal(); resetDialog.current.querySelector('button')?.focus();
    }
  }, [resetStudent]);
  const activeClass = classes.find(x => x.id === classId);
  function clearPrivate() {
    revision.current++; setTeacher(null); setEmail(''); setPassword(''); setNewClass(''); setClasses([]); setClassId(''); setStudents([]);
    setRows([]); setIssues([]); setFileName(''); setBatch(null); setHistory([]); setCredentials([]); setResetStudent(null);
    pendingId.current = null; resetOperation.current = null; classOperation.current = null;
  }
  async function run(label: string, work: () => Promise<void>) {
    if (busy) return;
    setBusy(label); setMessage('');
    try { await work(); } catch (error) {
      if (error instanceof ApiError && error.status === 401) { clearPrivate(); await signOut(); }
      setMessage(error instanceof Error ? error.message : 'This request could not be confirmed.');
    } finally { setBusy(''); }
  }
  async function refresh(id = classId) {
    if (!id) return;
    const [roster, previous] = await Promise.all([api({ action: 'students', class_id: id }), api({ action: 'roster_history', class_id: id })]);
    setStudents(roster.students); setHistory(previous.batches.sort((a: any, b: any) => b.created_at.localeCompare(a.created_at)));
  }
  useEffect(() => { if (teacher && classId) void run('Loading roster', () => refresh(classId)); }, [classId]);
  async function login(event: React.FormEvent) {
    event.preventDefault(); await run('Signing in', async () => {
      await signIn(email, password); setPassword('');
      const me = await api({ action: 'me' });
      if (me.role !== 'teacher') { await signOut(); throw new Error('Use your teacher account for this workspace.'); }
      const data = await api({ action: 'classes' }); setTeacher(me.profile); setClasses(data.classes); setClassId(data.classes[0]?.id ?? '');
    });
  }
  async function loadFile(file?: File) {
    if (!file) return;
    const ticket = ++revision.current;
    await run('Checking roster', async () => {
      setRows([]); setIssues([]); setBatch(null); pendingId.current = null; setCredentials([]); setFileName(file.name);
      const parsed = await parseRoster(file);
      if (ticket !== revision.current) return;
      setRows(parsed.rows); setIssues(parsed.issues);
      if (!parsed.issues.length) {
        const checked = await api({ action: 'validate_roster', class_id: classId, rows: parsed.rows });
        if (ticket === revision.current) setIssues(checked.issues);
      }
    });
    if (input.current) input.current.value = '';
  }
  async function processImport(start = false) {
    await run('Creating accounts', async () => {
      let current = batch;
      if (start) {
        pendingId.current ??= crypto.randomUUID();
        const prepared = await api({ action: 'prepare_roster', operation_id: pendingId.current, class_id: classId, rows });
        if (prepared.issues?.length) { setIssues(prepared.issues); return; }
        current = prepared.batch; setBatch(current);
      }
      if (!current) throw new Error('Select an import to resume.');
      // Bounded chunks keep each hosted function below runtime limits.
      for (let i = 0; i < 10 && current!.state !== 'complete'; i++) {
        const previous = current!.completed;
        const result: { batch: Batch; busy?: boolean } = await api({ action: 'process_roster', operation_id: current!.id });
        current = result.batch; setBatch(current);
        if (result.busy || current!.completed === previous || current!.failed) break;
      }
      await refresh();
      if (current!.state !== 'complete') setMessage('Import is still open. Use “Check status” or “Resume import” to continue the same request.');
    });
  }
  function downloadCredentials() {
    const blob = new Blob(['\uFEFF' + credentialsCsv(credentials)], { type: 'text/csv;charset=utf-8' });
    const link = document.createElement('a'); link.href = URL.createObjectURL(blob); link.download = 'student-temporary-passwords.csv'; link.click();
    setTimeout(() => URL.revokeObjectURL(link.href), 1000);
  }
  function switchClass(id: string) {
    revision.current++; setClassId(id); setStudents([]); setRows([]); setIssues([]); setFileName(''); setBatch(null);
    setCredentials([]); pendingId.current = null; setMessage(''); setResetStudent(null);
  }
  return <div className={`workspace${fixtureMode ? ' fixture-mode' : ''}`}>
    {fixtureMode && <div className="fixture">Local fixture · fictional accounts only · no hosted Supabase connection</div>}
    <aside className="sidebar"><a href="/" className="brand"><img className="brand-logo" src="/brand/logo.png" alt=""/><span>Laro’t Wika<small>TEACHER WORKSPACE</small></span></a>
      <p className="nav-label">YOUR CLASSROOM</p><div className="nav-item selected"><span aria-hidden="true">▦</span> Student accounts</div>
      <div className="sidebar-note"><span className="small-label">ONE SHARED ACCOUNT</span><p>Use the same teacher account here and in the Android app.</p><p>Create lessons and view reports in the app.</p></div>
      <div className="teacher-chip"><span className="avatar">{teacher?.display_name.slice(0, 1) ?? 'T'}</span><span>{teacher?.display_name ?? 'Teacher access'}<small>{teacher ? 'Signed in' : 'Sign in to continue'}</small></span></div>
    </aside>
    <main>
      <header className="topbar"><span>Classroom / <strong>Student accounts</strong></span>{teacher && <button className="text-button" disabled={!!busy} onClick={() => void run('Signing out', async () => { clearPrivate(); await signOut(); })}>Sign out</button>}</header>
      {!teacher ? <section className="login-layout"><div className="welcome-copy"><img className="welcome-logo" src="/brand/logo.png" alt="Laro’t Wika"/><span className="eyebrow">MALIGAYANG PAGDATING, GURO</span><h1>A good start,<br/>for every learner.</h1><p className="lede">Prepare student accounts, review a class roster, and hand out each learner’s sign-in details.</p><div className="login-detail"><span>01</span><p>One teacher account.<br/><strong>Connected to your Android app.</strong></p></div></div>
        <form className="paper login" onSubmit={login}><span className="eyebrow">TEACHER SIGN IN</span><h2>Welcome back.</h2><p>Use the teacher account you use in the app.</p>
          {!configured && <div className="notice">Sign-in is temporarily unavailable. Please contact the project administrator.</div>}
          <label>Email<input type="email" value={email} required autoComplete="username" onChange={e => setEmail(e.target.value)} disabled={!!busy}/></label>
          <label>Password<input type="password" value={password} required autoComplete="current-password" onChange={e => setPassword(e.target.value)} disabled={!!busy}/></label>
          <button className="primary" disabled={!!busy || !configured}>{busy || 'Open teacher workspace'}<span aria-hidden="true">→</span></button>
          <p className="hint account-help">New teacher or forgot your password? Open Laro’t Wika on Android to create or recover your account, then sign in here.</p>
          {fixtureMode && <p className="hint">Test account: teacher@example.test<br/>Password: FictionalTeacher!2026</p>}
        </form></section> : <>
        <section className="page-heading"><div><span className="eyebrow">CLASSROOM ESSENTIALS</span><h1>Student accounts</h1><p>A class roster, ready for learning.</p></div><span className="phase-badge">ACCOUNT SETUP</span></section>
        <section className="class-bar paper"><label>Your class<select value={classId} disabled={!!busy} onChange={e => switchClass(e.target.value)}><option value="">Choose a class</option>{classes.map(x => <option key={x.id} value={x.id}>{x.name}</option>)}</select></label>
          <form className="new-class" onSubmit={e => { e.preventDefault(); void run('Creating class', async () => {
            const name = newClass.trim(); if (!classOperation.current || classOperation.current.name !== name) classOperation.current = { id: crypto.randomUUID(), name };
            const result = await api({ action: 'create_class', name, operation_id: classOperation.current.id });
            setClasses(x => [...x.filter(c => c.id !== result.class.id), result.class]); switchClass(result.class.id); setNewClass(''); classOperation.current = null;
          }); }}><label>New class name<input value={newClass} maxLength={100} required placeholder="e.g. Grade 6 · Sampaguita" disabled={!!busy} onChange={e => setNewClass(e.target.value)}/></label><button className="secondary" disabled={!!busy}>Add class</button></form></section>
        {classId && <div className="content-grid"><section className="paper import-panel"><div className="section-title"><span className="step">01</span><div><h2>Bring in your roster</h2><p>CSV or Word, using one simple template.</p></div></div>
          <div className="template-links"><a href="/templates/student-roster.csv" download>↓ CSV template</a><a href="/templates/student-roster.docx" download>↓ Word template</a></div>
          <label className={`upload ${busy ? 'disabled' : ''}`}><span className="upload-icon" aria-hidden="true">↥</span><strong>{fileName || 'Choose a student roster'}</strong><span>CSV or DOCX · up to 100 students · 2 MB</span><input ref={input} type="file" accept=".csv,.docx" disabled={!!busy || !!credentials.length} onChange={e => void loadFile(e.target.files?.[0])}/></label>
          <p className="hint">Use three columns: <strong>username</strong>, <strong>first_name</strong>, <strong>last_name</strong>. For Word, use the single table in the template. Passwords are generated for you.</p>
          {!!rows.length && <div className="review"><div className="review-header"><h3>Review before creating</h3><span>{rows.length} students</span></div><div className="table-scroll"><table><thead><tr><th>Username</th><th>First name</th><th>Last name</th></tr></thead><tbody>{rows.map((x, i) => <tr key={i}><td>{x.username}</td><td>{x.first_name}</td><td>{x.last_name}</td></tr>)}</tbody></table></div></div>}
          {!!issues.length && <div className="error-list" role="alert"><strong>Fix these rows and upload again.</strong><ul>{issues.map((x, i) => <li key={i}>Row {x.row}, {x.field}: {x.message}</li>)}</ul></div>}
          {!!rows.length && !batch && <button className="primary full" disabled={!!busy || !!issues.length} onClick={() => void processImport(true)}>{busy || `Create ${rows.length} student accounts`}<span aria-hidden="true">→</span></button>}
          {batch && <div className="batch"><div className="review-header"><h3>{batch.state === 'complete' ? 'Accounts are ready' : 'Account setup in progress'}</h3><strong>{batch.completed} / {batch.total}</strong></div><progress max={batch.total} value={batch.completed}/><p className="hint">Import reference: {batch.id}</p>
            <div className="button-row"><button className="secondary" disabled={!!busy} onClick={() => void run('Checking status', async () => { const r = await api({ action: 'roster_status', operation_id: batch.id }); setBatch(r.batch); await refresh(); })}>Check status</button>
            {batch.state !== 'complete' && <button className="primary" disabled={!!busy} onClick={() => void processImport()}>Resume import</button>}
            {batch.credentials_available && !credentials.length && <button className="primary" disabled={!!busy} onClick={() => void run('Retrieving passwords', async () => { const r = await api({ action: 'take_credentials', operation_id: batch.id }); setCredentials(r.credentials); setBatch({ ...batch, credentials_available: false }); })}>Retrieve temporary passwords</button>}</div>
            {!batch.credentials_available && !credentials.length && batch.state === 'complete' && <p>Passwords have been retrieved. If the handoff was lost, reset the student’s password below.</p>}
          </div>}
        </section><aside className="right-column"><section className="summary"><span className="small-label">{activeClass?.name}</span><div className="big-count">{students.filter(x => x.status === 'active').length}<span>student accounts</span></div><div className="summary-rule"/><p>Each learner gets a username and temporary password.</p><p>They’ll choose a new password the first time they sign in.</p></section>
          <section className="paper help-card"><span className="eyebrow">A QUICK CHECK</span><h3>Keep usernames unique.</h3><p>Usernames work across the app. Capital letters do not create a different username.</p><p>Use 3–32 letters, numbers, dots, underscores or hyphens.</p></section>
          {!!history.length && <section className="paper help-card"><h3>Recent imports</h3>{history.slice(0, 8).map(x => <button className="history-item" key={x.id} disabled={!!busy || !!credentials.length} onClick={() => void run('Opening import', async () => { const r = await api({ action: 'roster_status', operation_id: x.id }); setBatch(r.batch); setRows([]); setIssues([]); pendingId.current = x.id; })}><span>{new Date(x.created_at).toLocaleDateString()} · {x.state}</span><small>{x.id.slice(0, 8)} →</small></button>)}</section>}
        </aside></div>}
        {credentials.length > 0 && <section className="paper credential-panel" aria-label="Temporary passwords"><span className="eyebrow">PRIVATE HANDOFF</span><h2>Save these details now.</h2><p>These passwords are shown once. Share each row only with its learner. Closing this view or signing out clears it.</p><div className="table-scroll"><table><thead><tr><th>Username</th><th>Temporary password</th></tr></thead><tbody>{credentials.map(x => <tr key={x.username}><td>{x.username}</td><td><code>{x.temporary_password}</code></td></tr>)}</tbody></table></div><div className="button-row"><button className="primary" onClick={downloadCredentials}>Download private CSV</button><button className="secondary" onClick={() => { setCredentials([]); setMessage('Password handoff cleared from this page.'); }}>I have saved the details · clear view</button></div></section>}
        {classId && <section className="paper roster-panel"><div className="section-title"><span className="step">02</span><div><h2>Your students</h2><p>{activeClass?.name} · Class code: {activeClass?.code} · account status and recovery</p></div></div>{!students.length ? <div className="empty">Your first roster starts here. Upload a template above to create accounts.</div> : <div className="table-scroll"><table><thead><tr><th>Student</th><th>Username</th><th>Status</th><th>Account help</th></tr></thead><tbody>{students.map(s => <tr key={s.id}><td><strong>{s.first_name} {s.last_name}</strong></td><td>{s.username}</td><td><span className={`status ${s.status === 'active' ? '' : 'pending'}`}>{s.status !== 'active' ? s.status : s.must_change_password ? 'First sign-in pending' : !s.enrollment_confirmed ? 'Class code pending' : 'Active'}</span></td><td><button className="text-button" disabled={!!busy || !!credentials.length || s.status === 'provisioning'} onClick={() => setResetStudent(s)}>Reset password</button></td></tr>)}</tbody></table></div>}</section>}
      </>}
      {message && <div className="message" role="alert"><span>{message}</span><button aria-label="Dismiss message" onClick={() => setMessage('')}>×</button></div>}
      {busy && <div className="working" role="status">{busy}…</div>}
      <footer>Laro’t Wika · A thoughtful start to Filipino learning.</footer>
    </main>
    {resetStudent && <dialog ref={resetDialog} className="paper modal" aria-labelledby="reset-title" onCancel={e => { if (busy) e.preventDefault(); else setResetStudent(null); }}><h2 id="reset-title">Reset {resetStudent.username}’s password?</h2><p>The current password will stop working. The learner will receive a new temporary password and choose a new one on sign-in.</p><div className="button-row"><button autoFocus className="secondary" disabled={!!busy} onClick={() => setResetStudent(null)}>Cancel</button><button className="primary" disabled={!!busy} onClick={() => void run('Resetting password', async () => {
      if (!resetOperation.current || resetOperation.current.student !== resetStudent.id) resetOperation.current = { id: crypto.randomUUID(), student: resetStudent.id };
      const r = await api({ action: 'reset_password', student_id: resetStudent.id, operation_id: resetOperation.current.id });
      setCredentials(r.credentials); setResetStudent(null); resetOperation.current = null; await refresh();
      if (r.delivered) setMessage('This reset was already delivered. If those details were lost, request a new reset.');
    })}>{busy || 'Generate new password'}</button></div></dialog>}
  </div>;
}
createRoot(document.getElementById('root')!).render(<App/>);

