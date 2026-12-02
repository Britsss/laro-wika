// Actions are interpreted by the native capture harness. Each case starts fresh.
const teacher = 'ana.demo@example.test';
const student = 'sample.learner';
const temporary = 'FictionalStudent!2026';
const replacement = 'FictionalNew!2026';
const fill = values => ['fill', values];
const call = method => ['call', method];
const login = (role, identity, password = temporary) => [
  ['open', role], fill({ identity, password }), call('_submit_login'),
];
const signup = ['open', 'signup'];
const signupPassword = [
  signup, fill({ name: 'Ana Demo', email: teacher }), call('_teacher_details_next'),
];
const passwordFields = fill({ replacement, confirmation: replacement });
const submitPassword = call('_teacher_password_next');
const recover = ['open', 'recovery'];
const sendReset = [recover, fill({ email: teacher }), call('_teacher_details_next')];
const verify = [fill({ verification: '12345678' }), call('_teacher_verify')];
const signupCode = ['open', 'signup-code'];
const recoveryCode = ['open', 'recovery-code'];
const submitSignup = [...signupPassword, passwordFields, submitPassword];
const resetPassword = [recoveryCode, ...verify, ['dismiss']];
const studentPassword = ['open', 'password'];
const studentFields = fill({ current: temporary, replacement, confirmation: replacement });
const saveStudent = call('_submit_password');
const classCode = ['open', 'class-code'];
const lookup = [classCode, fill({ code: 'BUKAS6' }), call('_lookup_class')];
const join = call('_join_class');
const help = call('_show_help');
const bad = (request, code) => ({ request, code });
const pending = request => ({ request, delay: true });

const standardViews = [
  { id: '390x844', width: 390, height: 844 },
  { id: '720x1280', width: 720, height: 1280 },
  { id: '1200x800', width: 1200, height: 800 },
];

const scenes = [];
function flow(role, name, route, entries) {
  for (const [id, title, condition, steps, screen, options = {}] of entries) {
    const { short, keyboard, notice, inline, via, ...fixture } = options;
    const views = [...standardViews];
    if (short) views.push({ id: '320x500', width: 320, height: 500 }, { id: '320x500-scrolled', width: 320, height: 500, scroll: true });
    if (keyboard) views.push({ id: '390x844-keyboard', width: 390, height: 844, keyboard });
    if (inline) views.push({ id: '390x844-inline', width: 390, height: 844, inline });
    scenes.push({ id, role, flow: name, title, condition, route: via ? route + ' › ' + via : route, screen, steps, views, fixture, notice, simulation: !!fixture.request });
  }
}

flow('Shared', 'Start and return', 'Open Laro’t Wika', [
  ['landing', 'Choose a role', 'Default', [], 'landing'],
  ['restore-loading', 'Checking a saved session', 'Loading', [['restore']], 'restoring', { ...pending('refresh'), via: 'Open with a saved session' }],
  ['restore-retry', 'Saved session needs a connection', 'Connection', [['restore']], 'restoring', { ...bad('refresh', 'network'), notice: 'Hindi makakonekta', via: 'Open offline with a saved session' }],
  ['restore-retry-success', 'Retry opens the saved account', 'Success', [['restore'], ['retry-restore']], 'student_home', { ...bad('refresh', 'network'), enrollment: 'ready', via: 'Open offline › Subukan muli after reconnecting' }],
  ['restore-signout', 'Return to role selection', 'Success', [['restore'], ['notice-action', 'secondary']], 'landing', { ...bad('refresh', 'network'), via: 'Open offline › Mag-sign out' }],
  ...['student', 'teacher'].map(role => [`${role}-expired`, `Expired ${role} session`, 'Session', [['open', role], ['expire']], `${role}_login`, { notice: 'Paso na ang session', via: 'Resume after the session expires' }]),
]);

for (const [role, label, identity, request] of [
  ['teacher', 'Teacher', teacher, 'teacher-login'],
  ['student', 'Student', student, 'student-login'],
]) {
  const open = ['open', role];
  const submit = call('_submit_login');
  const screen = `${role}_login`;
  const valid = login(role, identity);
  const entries = [
    [request, `${label} sign-in`, 'Default', [open], screen, { short: role === 'student' }],
    [`${role}-login-required`, 'Missing sign-in details', 'Validation', [open, submit], screen, { notice: true, inline: 'identity', via: 'Submit an empty form' }],
    [`${role}-login-visible`, 'Password revealed', 'Interaction', [open, fill({ password: temporary }), ['eye', 'password']], screen, { via: 'Toggle password visibility with a fictional password' }],
    [`${role}-login-loading`, 'Sign-in in progress', 'Loading', valid, screen, { ...pending(request), via: 'Submit valid credentials on a slow connection' }],
    [`${role}-login-rejected`, 'Credentials rejected', 'Error', valid, screen, { ...bad(request, 'invalid_credentials'), notice: true, via: 'Submit incorrect credentials' + (role === 'student' ? ' or use an inactive account' : '') }],
    [`${role}-login-offline`, 'Sign-in connection lost', 'Connection', valid, screen, { ...bad(request, 'network'), notice: true, via: 'Submit while the service is unreachable' }],
    [`${role}-login-limit`, 'Too many attempts', 'Error', valid, screen, { ...bad(request, 'rate_limited'), notice: true, via: 'Sign-in rate limit is reached' }],
  ];
  if (role === 'teacher') entries.push(
    ['teacher-login-format', 'Malformed email address', 'Validation', login(role, 'ana.demo'), screen, { notice: true, inline: 'identity', via: 'Submit an invalid email address' }],
    ['teacher-login-unverified', 'Email needs confirmation', 'Session', valid, 'teacher_verify', { ...bad(request, 'email_not_confirmed'), notice: true, via: 'Sign in before confirming email' }],
    ['teacher-login-profile', 'Teacher profile unavailable', 'Error', valid, screen, { ...bad('onboard_teacher', 'unexpected_failure'), notice: true, via: 'Sign in while the teacher profile service is unavailable' }],
    ['teacher-login-success', 'Teacher workspace opens', 'Success', valid, 'teacher_home', { via: 'Submit confirmed teacher credentials' }],
  );
  else entries.push(
    ['student-login-first', 'First sign-in requires a new password', 'Success', valid, 'password_change', { enrollment: 'first', via: 'Sign in with a temporary password' }],
    ['student-login-pending', 'Enrollment still needs a class code', 'Success', valid, 'class_code', { enrollment: 'pending', via: 'Sign in after password setup, before joining a class' }],
    ['student-login-return', 'Returning student opens Home', 'Success', valid, 'student_home', { enrollment: 'ready', via: 'Sign in after class enrollment' }],
    ['student-help', 'Find a username or account', 'Help', [open, help], 'help', { via: 'Kailangan ng tulong?' }],
    ['student-help-expanded', 'Expand a help topic', 'Help', [open, help, ['toggle-help', 1]], 'help', { via: 'Kailangan ng tulong? › Nakalimutan ang password' }],
    ['student-help-collapsed', 'Collapse the open help topic', 'Help', [open, help, ['toggle-help', 0]], 'help', { via: 'Kailangan ng tulong? › Close the open topic' }],
  );
  flow(label, 'Sign in', 'Role selection › ' + (role === 'teacher' ? 'Guro' : 'Mag-aaral'), entries);
}

flow('Teacher', 'Sign up', 'Guro › Gumawa ng account', [
  ['signup', 'Name and email', 'Default', [signup], 'teacher_details'],
  ['signup-details-invalid', 'Correct name and email', 'Validation', [signup, fill({ email: 'ana.demo' }), call('_teacher_details_next')], 'teacher_details', { notice: true, inline: 'email', via: 'Magpatuloy with missing name and malformed email' }],
  ['signup-password', 'Create a password', 'Default', signupPassword, 'signup_password', { short: true, keyboard: 'confirmation', via: 'Enter name and email › Magpatuloy' }],
  ['signup-password-invalid', 'Correct password length and confirmation', 'Validation', [...signupPassword, fill({ replacement: 'short', confirmation: 'different' }), submitPassword], 'signup_password', { notice: true, inline: 'replacement', via: 'Submit a short, mismatched password' }],
  ['signup-pending', 'Account creation in progress', 'Loading', [...signupPassword, passwordFields, submitPassword], 'signup_password', { ...pending('signup'), via: 'Gumawa ng account on a slow connection' }],
  ['signup-duplicate', 'Check email for verification', 'Success', submitSignup, 'teacher_verify', { ...bad('signup', 'duplicate'), notice: 'Suriin ang iyong email', via: 'Submit signup with an existing email' }],
  ['signup-duplicate-login', 'Sign in from verification', 'Interaction', [...submitSignup, ['dismiss'], ['button', 'Kailangan ng tulong?'], ['button', 'Mag-sign in']], 'teacher_login', { ...bad('signup', 'duplicate'), via: 'Verification help › Mag-sign in' }],
  ['signup-duplicate-reset', 'Start recovery from verification', 'Interaction', [...submitSignup, ['dismiss'], ['button', 'Kailangan ng tulong?'], ['button', 'Nakalimutan ang password?']], 'teacher_details', { ...bad('signup', 'duplicate'), via: 'Verification help › Nakalimutan ang password?' }],
  ['signup-accepted', 'Check email for verification', 'Success', submitSignup, 'teacher_verify', { notice: 'Suriin ang iyong email', via: 'Gumawa ng account › Accepted response' }],
  ['signup-mail-failure', 'Account creation email failed', 'Error', submitSignup, 'signup_password', { ...bad('signup', 'email_send_failed'), notice: true, via: 'Submit while the mail service has an error' }],
  ['signup-verify', 'Enter the verification code', 'Default', [...submitSignup, ['dismiss']], 'teacher_verify', { short: true, keyboard: 'verification', via: 'Open the verification step after signup' }],
  ['signup-confirmed', 'Teacher email confirmed', 'Success', [...submitSignup, ['dismiss'], ...verify], 'teacher_home', { notice: 'Kumpirmado na ang email', via: 'Enter the verification code › Kumpirmahin ang email' }],
]);

flow('Teacher', 'Reset password', 'Guro › Nakalimutan ang password?', [
  ['recover', 'Request a password reset', 'Default', [recover], 'teacher_details'],
  ['recover-email-invalid', 'Reset email is invalid', 'Validation', [recover, fill({ email: 'invalid' }), call('_teacher_details_next')], 'teacher_details', { notice: true, inline: 'email', via: 'Submit a malformed email' }],
  ['recover-send-pending', 'Reset code request in progress', 'Loading', sendReset, 'teacher_details', { ...pending('recover'), via: 'Magpadala ng reset code on a slow connection' }],
  ['recover-send-failed', 'Reset request could not be confirmed', 'Error', sendReset, 'teacher_details', { ...bad('recover', 'request_failed'), notice: true, via: 'Magpadala ng reset code when the provider returns an error' }],
  ['recover-verify', 'Enter the password reset code', 'Default', sendReset, 'teacher_verify', { keyboard: 'verification', via: 'Magpadala ng reset code › Accepted response' }],
  ['recover-confirmed', 'Reset code confirmed', 'Success', [recoveryCode, ...verify], 'teacher_new_password', { notice: 'Kumpirmado na ang code', via: 'Kumpirmahin ang code' }],
  ['recover-password', 'Choose a replacement password', 'Default', resetPassword, 'teacher_new_password', { short: true, keyboard: 'confirmation', via: 'Enter the reset code and dismiss confirmation' }],
  ['recover-password-invalid', 'Correct replacement password', 'Validation', [...resetPassword, fill({ replacement: 'short', confirmation: 'different' }), submitPassword], 'teacher_new_password', { notice: true, inline: 'replacement', via: 'Submit a short, mismatched replacement' }],
  ['recover-save-pending', 'Password reset in progress', 'Loading', [...resetPassword, passwordFields, submitPassword], 'teacher_new_password', { ...pending('reset'), via: 'I-save ang password on a slow connection' }],
  ['recover-save-error', 'Password reset could not be saved', 'Error', [...resetPassword, passwordFields, submitPassword], 'teacher_new_password', { ...bad('reset', 'unexpected_failure'), notice: true, via: 'I-save ang password when the account service rejects the update' }],
  ['recover-reset-success', 'Password reset complete', 'Success', [...resetPassword, passwordFields, submitPassword], 'teacher_login', { notice: true, via: 'I-save ang password › Return to sign-in' }],
]);

for (const [id, name, route, open, resend] of [
  ['signup', 'Sign up', 'Guro › Gumawa ng account › Kumpirmahin ang email', signupCode, 'resend'],
  ['recover', 'Reset password', 'Guro › Nakalimutan ang password? › Reset code', recoveryCode, 'recover'],
]) {
  const send = [open, call('_teacher_send')];
  flow('Teacher', name, route, [
    [`${id}-code-format`, 'Code needs eight digits', 'Validation', [open, fill({ verification: '123' }), call('_teacher_verify')], 'teacher_verify', { notice: true, inline: 'verification', via: 'Submit an incomplete code' }],
    [`${id}-code-expired`, 'Code is incorrect or expired', 'Error', [open, ...verify], 'teacher_verify', { ...bad('verify', 'otp_expired'), notice: true, inline: 'verification', via: 'Submit a wrong or expired code' }],
    [`${id}-code-pending`, 'Checking the email code', 'Loading', [open, ...verify], 'teacher_verify', { ...pending('verify'), via: 'Confirm the code on a slow connection' }],
    [`${id}-code-change-email`, 'Change the email address', 'Interaction', [open, ['button', 'Palitan ang email']], 'teacher_details', { via: 'Palitan ang email' }],
    [`${id}-code-help`, 'Help finding the email code', 'Help', [open, ['button', 'Kailangan ng tulong?'], ['reveal', 'VerificationHelp']], 'teacher_verify', { via: 'Kailangan ng tulong? › Read the email guidance' }],
    [`${id}-code-connection`, 'Connection lost while checking the code', 'Connection', [open, ...verify], 'teacher_verify', { ...bad('verify', 'network'), notice: true, via: 'Confirm the code while the network is interrupted' }],
    [`${id}-resend-ready`, 'Resend is available', 'Interaction', [open], 'teacher_verify', { via: 'Wait for the resend countdown to finish' }],
    [`${id}-resend-pending`, 'Sending a fresh code', 'Loading', send, 'teacher_verify', { ...pending(resend), via: 'Humiling ng bagong code on a slow connection' }],
    [`${id}-resend-cooldown`, 'Resend countdown', 'Cooldown', send, 'teacher_verify', { via: 'Humiling ng bagong code › Wait before the next request' }],
    ...[
      ['email_address_not_authorized', 'Email address restricted', 'Error'],
      ['over_email_send_rate_limit', 'Email request limit reached', 'Error'],
      ['email_send_failed', 'Mail service error', 'Error'],
      ['unexpected_failure', 'Code request service error', 'Error'],
      ['network', 'Code delivery uncertain', 'Connection'],
    ].map(([code, title, condition]) => [`${id}-resend-${code}`, title, condition, send, 'teacher_verify', { ...bad(resend, code), notice: true, via: 'Humiling ng bagong code › ' + title }]),
  ]);
}

flow('Student', 'Temporary password', 'Mag-aaral › Sign in with a temporary password', [
  ['student-password', 'Set your own password', 'Default', [studentPassword], 'password_change', { short: true, keyboard: 'confirmation' }],
  ['student-password-help', 'Help with a temporary password', 'Help', [studentPassword, help], 'help', { via: 'Kailangan ng tulong?' }],
  ['student-password-required', 'Fill in the password fields', 'Validation', [studentPassword, saveStudent], 'password_change', { notice: true, inline: 'current', via: 'I-save at magpatuloy with empty fields' }],
  ['student-password-length', 'New password is too short', 'Validation', [studentPassword, fill({ current: temporary, replacement: 'short', confirmation: 'short' }), saveStudent], 'password_change', { notice: true, inline: 'replacement', via: 'Submit fewer than 15 characters' }],
  ['student-password-reuse', 'New password matches the temporary password', 'Validation', [studentPassword, fill({ current: temporary, replacement: temporary, confirmation: temporary }), saveStudent], 'password_change', { notice: true, inline: 'replacement', via: 'Reuse the temporary password' }],
  ['student-password-mismatch', 'Password confirmation differs', 'Validation', [studentPassword, studentFields, fill({ confirmation: temporary }), saveStudent], 'password_change', { notice: true, inline: 'confirmation', via: 'Submit different new and confirmation passwords' }],
  ['student-password-wrong', 'Temporary password rejected', 'Error', [studentPassword, studentFields, saveStudent], 'password_change', { ...bad('change_password', 'current_password'), notice: true, inline: 'current', via: 'Submit the wrong current password' }],
  ['student-password-loading', 'Saving the new password', 'Loading', [studentPassword, studentFields, saveStudent], 'password_change', { ...pending('change_password'), via: 'I-save at magpatuloy on a slow connection' }],
  ['student-password-retry', 'Connection lost while saving', 'Connection', [studentPassword, studentFields, saveStudent], 'password_change', { ...bad('change_password', 'network'), notice: true, via: 'Save while the connection is interrupted' }],
  ['student-password-retry-success', 'Password saved after reconnecting', 'Success', [studentPassword, studentFields, saveStudent, ['dismiss'], studentFields, saveStudent], 'class_code', { ...bad('change_password', 'network'), notice: 'Napalitan na ang password', via: 'Dismiss the connection notice › Re-enter passwords and retry' }],
  ['student-password-compromised', 'Choose a different password', 'Error', [studentPassword, studentFields, saveStudent], 'password_change', { ...bad('change_password', 'weak_password'), notice: true, inline: 'replacement', via: 'The password is flagged by screening' }],
  ['student-password-limit', 'Too many password attempts', 'Error', [studentPassword, studentFields, saveStudent], 'password_change', { ...bad('change_password', 'rate_limited'), notice: true, via: 'Reach the password-change rate limit' }],
  ['student-password-success', 'New password saved', 'Success', [studentPassword, studentFields, saveStudent], 'class_code', { notice: 'Napalitan na ang password', via: 'I-save at magpatuloy with a valid replacement' }],
]);

flow('Student', 'Join a class', 'Mag-aaral › Finish password setup › Class code', [
  ['class-code', 'Enter a class code', 'Default', [classCode, fill({ code: '' })], 'class_code', { keyboard: 'code' }],
  ['class-help', 'Help finding a class code', 'Help', [classCode, help], 'help', { via: 'Humingi ng tulong' }],
  ['class-format', 'Class code format is invalid', 'Validation', [classCode, fill({ code: 'abc' }), call('_lookup_class')], 'class_code', { notice: true, inline: 'code', via: 'Hanapin ang klase with fewer than six characters' }],
  ['class-not-found', 'Class is unavailable', 'Error', lookup, 'class_code', { ...bad('lookup_class', 'class_code'), notice: true, inline: 'code', via: 'Use an unknown, inactive, or unavailable class code' }],
  ['class-limit', 'Too many class lookups', 'Error', lookup, 'class_code', { ...bad('lookup_class', 'rate_limited'), notice: true, via: 'Reach the class lookup rate limit' }],
  ['class-lookup-offline', 'Class lookup connection lost', 'Connection', lookup, 'class_code', { ...bad('lookup_class', 'network'), notice: true, via: 'Hanapin ang klase while disconnected' }],
  ['class-lookup-loading', 'Looking up the class', 'Loading', lookup, 'class_code', { ...pending('lookup_class'), via: 'Hanapin ang klase on a slow connection' }],
  ['class-confirm', 'Confirm the class name', 'Default', lookup, 'class_confirm', { short: true, via: 'Hanapin ang klase with a valid code' }],
  ['class-confirm-help', 'Help from class confirmation', 'Help', [...lookup, help], 'help', { via: 'Hanapin ang klase › Kailangan ng tulong?' }],
  ['class-change-code', 'Return to edit the code', 'Interaction', [...lookup, ['button', 'Palitan ang code']], 'class_code', { via: 'Confirm the class name › Palitan ang code' }],
  ['class-join-loading', 'Joining the class', 'Loading', [...lookup, join], 'class_confirm', { ...pending('join_class'), via: 'Oo, sumali sa klase on a slow connection' }],
  ['class-join-rejected', 'Class could not be joined', 'Error', [...lookup, join], 'class_confirm', { ...bad('join_class', 'not_allowed'), notice: true, via: 'Class becomes unavailable before the join' }],
  ['class-join-uncertain', 'Join result is uncertain', 'Connection', [...lookup, join], 'class_confirm', { ...bad('join_class', 'network'), notice: true, via: 'Join reply is lost and enrollment remains pending' }],
  ['class-join-check-failed', 'Enrollment status cannot be verified', 'Connection', [...lookup, join], 'class_confirm', { ...bad('me', 'network'), notice: true, via: 'Join request returns but the profile check loses connection' }],
  ['class-join-reconciled', 'Enrollment confirmed after a lost reply', 'Success', [...lookup, join], 'student_home', { ...bad('join_class', 'committed'), notice: 'Nakasali ka na!', via: 'Join reply is lost after enrollment is saved' }],
  ['class-join-success', 'Joined the class', 'Success', [...lookup, join], 'student_home', { notice: 'Nakasali ka na!', via: 'Oo, sumali sa klase › Student Home' }],
]);

export { scenes };
