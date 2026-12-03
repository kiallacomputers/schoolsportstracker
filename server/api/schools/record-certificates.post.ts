import { createError, getHeader, readBody, setResponseHeader } from 'h3'
import { sendGraphMail } from '../../utils/graphMail'

const uuid = /^[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}$/i
const escapeHtml = (value: string) => value.replace(/[&<>"']/g, char => ({
 '&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;',
}[char] || char))

type RecordRecipient = {
 result_id: string; student_id: string; student_name: string; student_email: string | null
 school_name: string; competition_name: string; event_name: string; age_group: string | null
 division: string | null; record_scope: string; performance_value: number; measurement: string; achieved_on: string | null
}

function performance(record: RecordRecipient) {
 const value = Number(record.performance_value)
 if (record.measurement === 'distance_mm') return (value / 1000).toFixed(3) + ' m'
 if (['time_ms','duration_ms'].includes(record.measurement)) {
  const hundredths = Math.round(value / 10)
  return Math.floor(hundredths / 6000) + ':' + String(Math.floor(hundredths / 100) % 60).padStart(2,'0')
   + '.' + String(hundredths % 100).padStart(2,'0')
 }
 return String(value)
}

function certificateBody(record: RecordRecipient, signer = '') {
 const heading = record.record_scope === 'ISR' ? 'Inter-school record' : 'School record'
 const event = [record.event_name,record.age_group,record.division].filter(Boolean).join(' · ')
 const date = record.achieved_on ? new Intl.DateTimeFormat('en-AU',{
  day:'numeric',month:'long',year:'numeric',timeZone:'UTC',
 }).format(new Date(record.achieved_on + 'T00:00:00Z')) : ''
 return [
  '<main><p>' + escapeHtml(record.school_name) + '</p><h1>Record Achievement Certificate</h1>',
  '<p>Presented to</p><h2>' + escapeHtml(record.student_name) + '</h2>',
  '<p>For setting a ' + heading.toLowerCase() + ' in</p><p>' + escapeHtml(event) + '</p>',
  '<strong>' + escapeHtml(performance(record)) + '</strong><p>' + escapeHtml(record.competition_name) + '</p>',
  date ? '<p>' + escapeHtml(date) + '</p>' : '',
  signer ? '<div class="signature"><span>' + escapeHtml(signer) + '</span></div>' : '',
  '</main>',
 ].join('')
}

function certificateDocument(records: RecordRecipient[], signer = '') {
 return '<!doctype html><html lang="en-AU"><meta charset="utf-8"><title>Record Achievement Certificates</title>'
  + '<style>@page{size:A4 landscape;margin:16mm}body{font-family:Georgia,serif;color:#142a45;text-align:center;margin:0}main{border:6px double #84671c;padding:28px;max-width:900px;margin:16px auto;break-inside:avoid}h1{font-size:40px;margin:16px 0}h2{font-size:38px;margin:14px 0}strong{font-size:25px}.signature{margin:42px auto 0;border-top:1px solid #142a45;width:260px;padding-top:8px;overflow-wrap:anywhere}@media print{main{margin:0 auto}main+main{break-before:page}}</style><body>'
  + records.map(record=>certificateBody(record,signer)).join('') + '</body></html>'
}

export default defineEventHandler(async event => {
 const authorization = getHeader(event,'authorization') || ''
 if (!/^Bearer\s+\S+$/i.test(authorization)) throw createError({statusCode:401,statusMessage:'Sign in required'})
 const body = await readBody<{ competition?:string; result?:string; student?:string; scope?:string; download?:boolean; signer?:string }>(event)
 const competition = body?.competition || ''
 if (!uuid.test(competition)) throw createError({statusCode:400,statusMessage:'Select a competition'})
 const sending = body.result !== undefined || body.student !== undefined || body.scope !== undefined
 const downloading = body.download === true
 const signer = typeof body.signer === 'string' ? body.signer.trim() : ''
 if (downloading && (sending || !signer || signer.length>100)) {
  throw createError({statusCode:400,statusMessage:'Enter a signer name of up to 100 characters'})
 }
 if (sending && (!uuid.test(body.result || '') || !uuid.test(body.student || '') || !['SR','ISR'].includes(body.scope || ''))) {
  throw createError({statusCode:400,statusMessage:'Select a record and student'})
 }
 const url = (process.env.SUPABASE_URL || process.env.NUXT_PUBLIC_SUPABASE_URL || '').replace(/\/$/,'')
 const key = process.env.NUXT_PUBLIC_SUPABASE_KEY || process.env.SUPABASE_KEY
 if (!url || !key) throw createError({statusCode:503,statusMessage:'Records service unavailable'})
 const response = await fetch(url + '/rest/v1/rpc/competition_record_certificates',{
  method:'POST',headers:{apikey:key,Authorization:authorization,'Content-Type':'application/json'},
  body:JSON.stringify({p_competition:competition}),
 })
 if (!response.ok) throw createError({statusCode:response.status===401 ? 401 : 502,statusMessage:'Could not load competition records'})
 const records = await response.json() as RecordRecipient[]
 if (downloading) {
  if (!records.length) throw createError({statusCode:404,statusMessage:'No verified records to download'})
  setResponseHeader(event,'Cache-Control','private, no-store')
  return {html:certificateDocument(records,signer)}
 }
 if (!sending) return {
  records:records.map(({student_email,...record})=>({...record,can_email:Boolean(student_email),mark:performance(record)})),
 }
 const record = records.find(item=>item.result_id===body.result && item.student_id===body.student && item.record_scope===body.scope)
 if (!record) throw createError({statusCode:404,statusMessage:'The published record is no longer available'})
 if (!record.student_email) throw createError({statusCode:422,statusMessage:'This student has no email address'})
 await sendGraphMail({
  to:record.student_email,
  subject:'Your SportsTracker record certificate',
  text:'Congratulations, ' + record.student_name + '! Your record certificate for ' + record.event_name
   + ' at ' + record.competition_name + ' is attached. Open the certificate in a browser to print or save it as PDF.',
  attachment:{name:'SportsTracker Record Certificate.html',contentType:'text/html',
   contentBytes:Buffer.from(certificateDocument([record]),'utf8').toString('base64')},
 })
 return {accepted:true}
})
