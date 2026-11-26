// Server-only Google Cloud Speech V2 transport. Audio and transcripts are never logged.
export async function transcribeFilipino(content: string, read: (name: string) => string | undefined): Promise<string> {
  if (!/^[A-Za-z0-9+/]+={0,2}$/.test(content) || content.length > 1280000) throw new Error('Invalid audio');
  const account = JSON.parse(read('GOOGLE_SPEECH_SERVICE_ACCOUNT') || '{}');
  if (!account.client_email || !account.private_key || !account.project_id) throw new Error('Speech configuration unavailable');
  const encode = (value: string) => btoa(value).replace(/=/g, '').replace(/\+/g, '-').replace(/\//g, '_');
  const now = Math.floor(Date.now() / 1000);
  const unsigned = encode(JSON.stringify({alg:'RS256',typ:'JWT'})) + '.' + encode(JSON.stringify({iss:account.client_email,scope:'https://www.googleapis.com/auth/cloud-platform',aud:'https://oauth2.googleapis.com/token',iat:now,exp:now+3600}));
  const pem = account.private_key.replace(/-----[^-]+-----|\s/g, '');
  const key = await crypto.subtle.importKey('pkcs8', Uint8Array.from(atob(pem), c=>c.charCodeAt(0)), {name:'RSASSA-PKCS1-v1_5',hash:'SHA-256'}, false, ['sign']);
  const signature = new Uint8Array(await crypto.subtle.sign('RSASSA-PKCS1-v1_5', key, new TextEncoder().encode(unsigned)));
  const assertion = unsigned + '.' + encode(Array.from(signature, b=>String.fromCharCode(b)).join(''));
  const tokenResponse = await fetch('https://oauth2.googleapis.com/token', {method:'POST',body:new URLSearchParams({grant_type:'urn:ietf:params:oauth:grant-type:jwt-bearer',assertion}),signal:AbortSignal.timeout(8000)});
  if (!tokenResponse.ok) throw new Error('Speech authentication unavailable');
  const token = await tokenResponse.json();
  const response = await fetch(`https://asia-southeast1-speech.googleapis.com/v2/projects/${encodeURIComponent(account.project_id)}/locations/asia-southeast1/recognizers/_:recognize`, {
    method:'POST',headers:{Authorization:`Bearer ${token.access_token}`,'Content-Type':'application/json'},signal:AbortSignal.timeout(18000),
    body:JSON.stringify({config:{explicitDecodingConfig:{encoding:'LINEAR16',sampleRateHertz:16000,audioChannelCount:1},languageCodes:['fil-PH'],model:'chirp_2'},content})
  });
  if (!response.ok) throw new Error('Speech recognition unavailable');
  const result = await response.json();
  return (result.results ?? []).map((item: {alternatives?: {transcript?: string}[]})=>item.alternatives?.[0]?.transcript ?? '').join(' ').trim().slice(0,4096);
}
