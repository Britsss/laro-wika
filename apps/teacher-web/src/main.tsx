import React, { useEffect, useRef, useState } from 'react';
import { createRoot } from 'react-dom/client';
import { api, ApiError, authStorageKey, configured, fixtureMode, getAccessToken, signIn, signOut } from './api.ts';
import { credentialsCsv, parseRoster } from './roster.ts';
import type { Batch, ClassRecord, RosterRow, RowIssue, Student } from '../../../supabase/functions/_shared/contracts.ts';
import csvTemplate from '../templates/student-roster.csv?url&inline';
import wordTemplate from '../templates/student-roster.docx?url&inline';
import './style.css';

type Credential = { username: string; temporary_password: string };
type ImportHistory = Pick<Batch, 'id' | 'state'> & { created_at: string };

function storedUserId(value: string | null): string | undefined {
  try { return value ? JSON.parse(value)?.user?.id : undefined; }
  catch { return undefined; }
}

function App() {
  const [teacher, setTeacher] = useState<{ id: string; display_name: string } | null>(null);
  const [restoring, setRestoring] = useState(configured);
  const [email, setEmail] = useState(''), [password, setPassword] = useState('');
  const [classes, setClasses] = useState<ClassRecord[]>([]), [classId, setClassId] = useState('');
  const [newClass, setNewClass] = useState(''), [students, setStudents] = useState<Student[]>([]);
  const [rows, setRows] = useState<RosterRow[]>([]), [issues, setIssues] = useState<RowIssue[]>([]), [fileName, setFileName] = useState('');
  const [batch, setBatch] = useState<Batch | null>(null), [history, setHistory] = useState<ImportHistory[]>([]);
  const [sourceRows, setSourceRows] = useState<number[]>([]);
  const [validated, setValidated] = useState(false);
  const [unconfirmed, setUnconfirmed] = useState(false);
  const [credentials, setCredentials] = useState<Credential[]>([]), [busy, setBusy] = useState(''), [message, setMessage] = useState('');
  const [resetStudent, setResetStudent] = useState<Student | null>(null);
  const pendingId = useRef<string | null>(null), classOperation = useRef<{ id: string; name: string } | null>(null);
  const resetOperation = useRef<{ id: string; student: string } | null>(null);
  const running = useRef(false);
  const resetDialog = useRef<HTMLDialogElement>(null);
  const credentialHeading = useRef<HTMLHeadingElement>(null);
  useEffect(() => {
    if (credentials.length) credentialHeading.current?.focus();
  }, [credentials]);
  useEffect(() => {
    if (resetStudent && resetDialog.current && !resetDialog.current.open) {
      resetDialog.current.showModal(); resetDialog.current.querySelector('button')?.focus();
    }
  }, [resetStudent]);
  const activeClass = classes.find(x => x.id === classId);
  const studentCount = `${rows.length} ${rows.length === 1 ? 'student' : 'students'}`;
  function clearImport() {
    setRows([]); setIssues([]); setSourceRows([]); setFileName(''); setBatch(null);
    setValidated(false); setUnconfirmed(false);
    pendingId.current = null;
  }
  function clearPrivate() {
    clearImport();
    setTeacher(null); setEmail(''); setPassword(''); setNewClass(''); setClasses([]); setClassId(''); setStudents([]);
    setHistory([]); setCredentials([]); setResetStudent(null);
    resetOperation.current = null; classOperation.current = null;
  }
  async function run(label: string, work: () => Promise<void>) {
    if (running.current) return;
    running.current = true;
    setBusy(label); setMessage('');
    try { await work(); } catch (error) {
      if (error instanceof ApiError && error.status === 401) {
        clearPrivate();
        await signOut().catch(() => {});
      }
      setMessage(error instanceof Error ? error.message : 'This request could not be confirmed.');
    } finally {
      running.current = false;
      setBusy('');
    }
  }
  async function refresh(id = classId) {
    if (!id) return;
    const [roster, previous] = await Promise.all([
      api<{ students: Student[] }>({ action: 'students', class_id: id }),
      api<{ batches: ImportHistory[] }>({ action: 'roster_history', class_id: id }),
    ]);
    setStudents(roster.students);
    setHistory(previous.batches.sort((a, b) => b.created_at.localeCompare(a.created_at)));
  }
  async function loadWorkspace() {
    const me = await api({ action: 'me' }).catch(error => {
      if (error instanceof ApiError && error.status === 403) {
        throw new ApiError('teacher_required', 'Use an active teacher account for this workspace.', 401);
      }
      throw error;
    });
    if (me.role !== 'teacher') {
      throw new ApiError('teacher_required', 'Use your teacher account for this workspace.', 401);
    }
    const data = await api<{ classes: ClassRecord[] }>({ action: 'classes' });
    await switchClass(data.classes[0]?.id ?? '');
    setTeacher(me.profile);
    setClasses(data.classes);
  }
  async function login(event: React.FormEvent) {
    event.preventDefault(); await run('Signing in', async () => {
      await signIn(email, password);
      setPassword('');
      await loadWorkspace();
    });
  }
  async function loadFile(file?: File) {
    if (!file) return;
    await run('Checking roster', async () => {
      clearImport();
      setFileName(file.name);
      const parsed = await parseRoster(file);
      setRows(parsed.rows); setIssues(parsed.issues); setSourceRows(parsed.sourceRows);
      if (!parsed.issues.length) {
        const checked = await api<{ issues: RowIssue[] }>({ action: 'validate_roster', class_id: classId, rows: parsed.rows });
        setIssues(checked.issues);
        setValidated(checked.issues.length === 0);
      }
    });
  }
  async function processImport() {
    await run('Creating accounts', async () => {
      let current = batch;
      if (!current) {
        if (!validated || !classId || issues.length) return;
        pendingId.current ??= crypto.randomUUID();
        try {
          const prepared = await api<{ batch?: Batch; issues?: RowIssue[] }>({
            action: 'prepare_roster', operation_id: pendingId.current, class_id: classId, rows,
          });
          if (prepared.issues?.length) {
            setIssues(prepared.issues);
            setValidated(false);
            setUnconfirmed(false);
            pendingId.current = null;
            return;
          }
          if (!prepared.batch) throw new ApiError('unconfirmed', 'Import confirmation is missing.');
          current = prepared.batch;
          setBatch(current);
          setUnconfirmed(false);
        } catch (error) {
          if (!(error instanceof ApiError) || error.code === 'unconfirmed' || error.status >= 500) {
            setUnconfirmed(true);
            throw new Error('Import confirmation was lost. Check its status or retry the same import.');
          }
          throw error;
        }
      }
      // Bounded chunks keep each hosted function below runtime limits.
      for (let i = 0; i < 10 && current.state !== 'complete'; i++) {
        const previous = current.completed;
        const result: { batch: Batch; busy?: boolean } = await api({ action: 'process_roster', operation_id: current.id });
        current = result.batch;
        setBatch(current);
        if (result.busy || current.completed === previous || current.failed) break;
      }
      await refresh();
      if (current.state !== 'complete') setMessage('Import is still open. Check its status or resume the same import.');
    });
  }
  async function checkImport(id: string, fromHistory = false) {
    await run('Checking import status', async () => {
      const { batch: latest } = await api<{ batch: Batch }>({ action: 'roster_status', operation_id: id });
      if (fromHistory) clearImport();
      pendingId.current = id;
      setBatch(latest);
      setUnconfirmed(false);
      await refresh();
    });
  }
  function downloadFile(blob: Blob, filename: string) {
    const link = document.createElement('a'); link.href = URL.createObjectURL(blob); link.download = filename; link.click();
    setTimeout(() => URL.revokeObjectURL(link.href), 1000);
  }
  function downloadCredentials() {
    const blob = new Blob(['\uFEFF' + credentialsCsv(credentials)], { type: 'text/csv;charset=utf-8' });
    downloadFile(blob, 'student-temporary-passwords.csv');
  }
  async function downloadPdfTemplate() {
    await run('Preparing PDF template', async () => {
      const { createPdfRosterTemplate } = await import('./pdf-template.ts');
      const bytes = await createPdfRosterTemplate();
      downloadFile(new Blob([new Uint8Array(bytes)], { type: 'application/pdf' }), 'student-roster.pdf');
    });
  }
  async function switchClass(id: string) {
    clearImport();
    setClassId(id); setStudents([]); setHistory([]);
    setCredentials([]); setResetStudent(null);
    await refresh(id);
  }
  useEffect(() => {
    if (!configured) return;
    function syncBrowserSession(event: StorageEvent) {
      // Refreshes rotate the tokens without changing the signed-in user.
      if (event.key === null || (event.key === authStorageKey && storedUserId(event.oldValue) !== storedUserId(event.newValue))) {
        location.reload();
      }
    }
    window.addEventListener('storage', syncBrowserSession);
    void run('Restoring session', async () => {
      if (await getAccessToken()) await loadWorkspace();
    }).finally(() => setRestoring(false));
    return () => window.removeEventListener('storage', syncBrowserSession);
  }, []);
  return <div className={`workspace${fixtureMode ? ' fixture-mode' : ''}`}>
    {fixtureMode && <div className="fixture">Local fixture · fictional accounts only · no hosted Supabase connection</div>}
    <main>
      <header className="topbar">
        <div className="brand"><img className="brand-logo" src={teacher ? '/brand/classroom.webp' : '/brand/logo.png'} alt=""/>
          <div><span>{teacher ? 'Klase · Laro’t Wika' : 'Laro’t Wika'}</span><h1>{teacher ? 'Student accounts' : 'Teacher portal'}</h1></div>
        </div>
        {teacher && <div className="account-tools"><span>{teacher.display_name}</span><button className="secondary" disabled={!!busy || !!credentials.length} onClick={() => void run('Signing out', async () => { await signOut(); clearPrivate(); })}>Sign out</button></div>}
      </header>
      {restoring ? null : !teacher ? <section className="login-layout">
        <div className="welcome-art"><img src="/brand/courtyard.webp" alt=""/></div>
        <form className="paper login" onSubmit={login}><h2>Teacher sign-in</h2><p>Use the teacher account you use in the app to create student accounts.</p>
          {!configured && <div className="notice">Sign-in is temporarily unavailable. Please contact the project administrator.</div>}
          <label>Email<input type="email" value={email} required autoComplete="username" onChange={e => setEmail(e.target.value)} disabled={!!busy}/></label>
          <label>Password<input type="password" value={password} required autoComplete="current-password" onChange={e => setPassword(e.target.value)} disabled={!!busy}/></label>
          <button className="primary" disabled={!!busy || !configured}>{busy || 'Open teacher workspace'}<span aria-hidden="true">→</span></button>
          <p className="hint account-help">New teacher or forgot your password? Open Laro’t Wika on Android to create or recover your account, then sign in here.</p>
        </form></section> : <>
        <section className="class-bar paper"><label>Your class<select value={classId} disabled={!!busy || unconfirmed || !!credentials.length} onChange={e => {
          const id = e.currentTarget.value;
          void run('Loading roster', () => switchClass(id));
        }}><option value="">Choose a class</option>{classes.map(x => <option key={x.id} value={x.id}>{x.name}</option>)}</select></label>
          <form className="new-class" onSubmit={e => { e.preventDefault(); void run('Creating class', async () => {
            const name = newClass.trim(); if (!classOperation.current || classOperation.current.name !== name) classOperation.current = { id: crypto.randomUUID(), name };
            const result = await api({ action: 'create_class', name, operation_id: classOperation.current.id });
            setClasses(x => [...x.filter(c => c.id !== result.class.id), result.class]); setNewClass(''); classOperation.current = null;
            await switchClass(result.class.id);
          }); }}><label>New class name<input value={newClass} maxLength={100} required placeholder="e.g. Grade 6 · Sampaguita" disabled={!!busy || unconfirmed || !!credentials.length} onChange={e => setNewClass(e.target.value)}/></label><button className="secondary" disabled={!!busy || unconfirmed || !!credentials.length}>Add class</button></form></section>
        {!classId && <p className="empty">Choose or create a class to upload a roster.</p>}
        {classId && <div className="content-grid"><section className="paper import-panel"><h2>Bulk upload</h2>
          <p>Download a template and enter a username, first name, and last name for each student.</p>
          <div className="template-links"><a href={csvTemplate} download="student-roster.csv">CSV template</a><button type="button" className="secondary" disabled={!!busy} onClick={() => void downloadPdfTemplate()}>Fillable PDF</button><a href={wordTemplate} download="student-roster.docx">Word template</a></div>
          <p id="upload-help" className="hint">For PDF, save the filled form and upload that copy. For Word, use the template’s single table. Passwords are generated for you.</p>
          <label className="upload"><span className="upload-icon" aria-hidden="true">↥</span><strong>{fileName || 'Choose a student roster'}</strong><span>CSV, PDF, or DOCX · up to 100 students · 2 MB</span><input type="file" aria-label="Choose a student roster" aria-describedby="upload-help" accept=".csv,.pdf,.docx" disabled={!!busy || unconfirmed || !!credentials.length} onChange={e => {
            const file = e.currentTarget.files?.[0];
            e.currentTarget.value = '';
            void loadFile(file);
          }}/></label>
          {!!rows.length && !batch && <div className="review"><div className="review-header"><h3>Review before creating</h3><span>{studentCount}</span></div><p>Destination: <strong>{activeClass?.name}</strong></p><div className="table-scroll" tabIndex={0} role="region" aria-label="Roster preview"><table><thead><tr><th>Row</th><th>Username</th><th>First name</th><th>Last name</th></tr></thead><tbody>{rows.map((x, i) => <tr key={i}><td>{sourceRows[i]}</td><td>{x.username}</td><td>{x.first_name}</td><td>{x.last_name}</td></tr>)}</tbody></table></div></div>}
          {!!issues.length && <div className="error-list" role="alert"><strong>Fix these rows and upload again.</strong><ul>{issues.map((x, i) => <li key={i}>Row {sourceRows[x.row - 2] ?? x.row}, {x.field}: {x.message}</li>)}</ul></div>}
          {!!rows.length && !batch && !unconfirmed && <button className="primary full" disabled={!!busy || !validated || !!issues.length} onClick={() => void processImport()}>{`Create ${rows.length} student ${rows.length === 1 ? 'account' : 'accounts'}`}<span aria-hidden="true">→</span></button>}
          {unconfirmed && <div className="batch"><h3>Import confirmation pending</h3><p>Check the status or retry with the same import reference.</p><div className="button-row">
            <button className="secondary" disabled={!!busy} onClick={() => void checkImport(pendingId.current!)}>Check status</button>
            <button className="primary" disabled={!!busy} onClick={() => void processImport()}>Retry same import</button>
          </div></div>}
          {batch && <div className="batch"><div className="review-header" aria-live="polite"><h3>{batch.state === 'complete' ? 'Accounts are ready' : batch.failed ? 'Some accounts need a retry' : 'Account setup in progress'}</h3><strong>{batch.completed} / {batch.total}</strong></div><progress aria-label="Accounts created" max={batch.total} value={batch.completed}/><p className="hint">Import reference: {batch.id}</p>
            {!!batch.failed && <ul className="error-list">{batch.students.filter(student => student.error).map(student => <li key={student.username}>{student.username}: {student.error}</li>)}</ul>}
            <div className="button-row"><button className="secondary" disabled={!!busy} onClick={() => void checkImport(batch.id)}>Check status</button>
            {batch.state !== 'complete' && <button className="primary" disabled={!!busy} onClick={() => void processImport()}>Resume import</button>}
            {batch.credentials_available && !credentials.length && <button className="primary" disabled={!!busy} onClick={() => void run('Retrieving passwords', async () => { const r = await api({ action: 'take_credentials', operation_id: batch.id }); setCredentials(r.credentials); setBatch({ ...batch, credentials_available: false }); })}>Retrieve temporary passwords</button>}</div>
            {!batch.credentials_available && !credentials.length && batch.state === 'complete' && <p>Passwords have been retrieved. If the handoff was lost, reset the student’s password below.</p>}
          </div>}
        </section><aside className="right-column">
          <section className="help-card"><h3>Usernames</h3><p>Use 3–32 letters, numbers, dots, underscores or hyphens. Start with a letter or number. Every username must be unique across the app, regardless of capitalization.</p></section>
          <section className="help-card"><div className="review-header"><h3>Import history</h3><button className="text-button" disabled={!!busy} onClick={() => void run('Refreshing class', () => refresh())}>Refresh</button></div>
          {history.length ? <div className="history-list">{history.map(x => <button className="history-item" key={x.id} disabled={!!busy || unconfirmed || !!credentials.length} onClick={() => void checkImport(x.id, true)}><span>{new Date(x.created_at).toLocaleString()} · {x.state === 'complete' ? 'Complete' : 'In progress'}</span><small>{x.id.slice(0, 8)}</small></button>)}</div> : <p>No imports for this class yet.</p>}</section>
        </aside></div>}
        {credentials.length > 0 && <section className="paper credential-panel" aria-label="Temporary passwords"><h2 ref={credentialHeading} tabIndex={-1}>Save temporary passwords</h2><p>These passwords are shown once. Share each row only with its learner.</p><div className="table-scroll" tabIndex={0} role="region" aria-label="Credential list"><table><thead><tr><th>Username</th><th>Temporary password</th></tr></thead><tbody>{credentials.map(x => <tr key={x.username}><td>{x.username}</td><td><code>{x.temporary_password}</code></td></tr>)}</tbody></table></div><div className="button-row"><button className="primary" onClick={downloadCredentials}>Download private CSV</button><button className="secondary" onClick={() => { setCredentials([]); setMessage('Password handoff cleared from this page.'); }}>I have saved the details · clear view</button></div></section>}
        {classId && <section className="paper roster-panel"><h2>Your students</h2><p>{activeClass?.name} · Class code: <strong>{activeClass?.code}</strong></p>{!students.length ? <p className="empty">No students in this class yet.</p> : <div className="table-scroll" tabIndex={0} role="region" aria-label="Class roster"><table><thead><tr><th>Student</th><th>Username</th><th>Status</th><th>Account help</th></tr></thead><tbody>{students.map(s => <tr key={s.id}><td><strong>{s.first_name} {s.last_name}</strong></td><td>{s.username}</td><td><span className={`status ${s.status === 'active' ? '' : 'pending'}`}>{s.status !== 'active' ? s.status : s.must_change_password ? 'First sign-in pending' : !s.enrollment_confirmed ? 'Class code pending' : 'Active'}</span></td><td><button className="text-button" disabled={!!busy || !!credentials.length || s.status === 'provisioning'} onClick={() => setResetStudent(s)}>Reset password</button></td></tr>)}</tbody></table></div>}</section>}
      </>}
      {message && <div className="message" role="alert"><span>{message}</span><button aria-label="Dismiss message" onClick={() => setMessage('')}>×</button></div>}
      {busy && <div className="working" role="status">{busy}…</div>}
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

