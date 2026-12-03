import { createError, getHeader, readBody, send, setResponseHeader } from 'h3'
import PDFDocument from 'pdfkit'
import { sendGraphMail } from '../../utils/graphMail'

const uuid = /^[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}$/i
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

async function certificatePdf(records: RecordRecipient[], signer: string, logo?: Buffer, primary = '#142a45', accent = '#ad8745'): Promise<Buffer> {
 const trackerLogo=await useStorage('assets:server').getItemRaw<Buffer>('sportstracker-certificate-logo.png')
 if (!trackerLogo) throw new Error('SportsTracker certificate logo is missing')
 const footerLogo=Buffer.from(trackerLogo)
 return new Promise((resolve,reject) => {
  const pdf = new PDFDocument({size:'A4',layout:'landscape',margin:45,autoFirstPage:false,
   info:{Title:'SportsTracker Record Certificates'}})
  const chunks:Buffer[]=[]
  pdf.on('data',chunk=>chunks.push(chunk))
  pdf.on('end',()=>resolve(Buffer.concat(chunks)))
  pdf.on('error',reject)
  for (const record of records) {
   pdf.addPage()
   const {width,height}=pdf.page
   const ink='#142a45'
   pdf.lineWidth(0.8).strokeColor(primary).rect(25,25,width-50,height-50).stroke()
   pdf.rect(25,25,width-50,110).fill(primary)
   pdf.rect(25,135,width-50,5).fill(accent)
   if (logo) pdf.image(logo,80,44,{fit:[86,72],align:'center',valign:'center'})
   const textWidth=width-144
   const centred=(text:string,top:number,size:number,font='Helvetica',maxHeight=38)=>{
    pdf.font(font).fontSize(size)
    let fittedSize=size
    while(pdf.heightOfString(text,{width:textWidth})>maxHeight&&fittedSize>10){
     fittedSize--
     pdf.fontSize(fittedSize)
    }
    pdf.text(text,72,top,{width:textWidth,align:'center',height:maxHeight,ellipsis:true})
   }
   const channels=primary.slice(1).match(/.{2}/g)!.map(hex=>parseInt(hex,16)/255)
   const luminance=channels.map(value=>value<=0.04045?value/12.92:((value+0.055)/1.055)**2.4)
   const whiteText=0.2126*luminance[0]+0.7152*luminance[1]+0.0722*luminance[2]<0.179
   pdf.fillColor(whiteText?'#ffffff':'#000000')
   const bannerLeft=logo?180:72
   pdf.font('Times-Bold').fontSize(24).text(record.school_name,bannerLeft,70,{
    width:width-2*bannerLeft,align:'center',height:54,ellipsis:true,
   })
   pdf.fillColor(ink)
   centred(record.record_scope==='ISR'?'Inter-school Record Certificate':'School Record Certificate',169,33,'Times-Italic',66)
   centred('Presented to',235,12)
   centred(record.student_name,259,43,'Times-Bold',75)
   pdf.lineWidth(1).strokeColor(accent).moveTo(width/2-190,335).lineTo(width/2+190,335).stroke()
   centred([record.age_group,record.division,record.event_name,performance(record)].filter(Boolean).join(' · '),356,20,'Times-Bold',52)
   const achieved=record.achieved_on?new Intl.DateTimeFormat('en-AU',{
    day:'numeric',month:'long',year:'numeric',timeZone:'UTC',
   }).format(new Date(record.achieved_on+'T00:00:00Z')):''
   centred([record.competition_name,achieved].filter(Boolean).join(' · '),416,15,'Helvetica',55)
   if(signer){
    pdf.lineWidth(0.8).strokeColor(ink).moveTo(width/2-135,508).lineTo(width/2+135,508).stroke()
    centred(signer,519,13,'Times-Italic')
   }
   pdf.image(footerLogo,width-190,500,{fit:[150,50],align:'right',valign:'bottom'})
  }
  pdf.end()
 })
}

async function demoLogo(records: RecordRecipient[]) {
 if (records[0]?.school_name!=='Demo School') return undefined
 const logo=await useStorage('assets:server').getItemRaw<Buffer>('demo-school-crest.png')
 return logo ? Buffer.from(logo) : undefined
}

export default defineEventHandler(async event => {
 const authorization = getHeader(event,'authorization') || ''
 if (!/^Bearer\s+\S+$/i.test(authorization)) throw createError({statusCode:401,statusMessage:'Sign in required'})
 const body = await readBody<{ competition?:string; result?:string; student?:string; scope?:string; download?:boolean; signer?:string; logo?:string; primary?:string; accent?:string }>(event)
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
  const validColour=(colour:unknown)=>typeof colour==='string'&&/^#[0-9a-f]{6}$/i.test(colour)
  if((body.primary!==undefined&&!validColour(body.primary))||(body.accent!==undefined&&!validColour(body.accent))) {
   throw createError({statusCode:400,statusMessage:'Choose valid certificate colours'})
  }
  const suppliedLogo=body.logo
  if (suppliedLogo!==undefined && (typeof suppliedLogo!=='string'||suppliedLogo.length>700000||!/^[A-Za-z0-9+/]+={0,2}$/.test(suppliedLogo))) {
   throw createError({statusCode:400,statusMessage:'Choose a PNG or JPEG logo under 500 KB'})
  }
  const logo=suppliedLogo?Buffer.from(suppliedLogo,'base64'):await demoLogo(records)
  if (suppliedLogo&&logo&&!(logo.subarray(0,8).equals(Buffer.from('89504e470d0a1a0a','hex'))||
   logo.subarray(0,3).equals(Buffer.from('ffd8ff','hex')))) {
   throw createError({statusCode:400,statusMessage:'Choose a valid PNG or JPEG logo'})
  }
  const pdf=await certificatePdf(records,signer,logo,body.primary,body.accent).catch(()=>{
   throw createError({statusCode:422,statusMessage:'Could not render the PDF. Check that the school logo is a valid PNG or JPEG.'})
  })
  setResponseHeader(event,'Content-Disposition','attachment; filename="SportsTracker Record Certificates.pdf"')
  return send(event,pdf,'application/pdf')
 }
 if (!sending) return {
  records:records.map(({student_email,...record})=>({...record,can_email:Boolean(student_email),mark:performance(record)})),
 }
 const record = records.find(item=>item.result_id===body.result && item.student_id===body.student && item.record_scope===body.scope)
 if (!record) throw createError({statusCode:404,statusMessage:'The published record is no longer available'})
 if (!record.student_email) throw createError({statusCode:422,statusMessage:'This student has no email address'})
 const pdf=await certificatePdf([record],'',await demoLogo([record]))
 await sendGraphMail({
  to:record.student_email,
  subject:'Your SportsTracker record certificate',
  text:'Congratulations, ' + record.student_name + '! Your record certificate for ' + record.event_name
   + ' at ' + record.competition_name + ' is attached.',
  attachment:{name:'SportsTracker Record Certificate.pdf',contentType:'application/pdf',
   contentBytes:pdf.toString('base64')},
 })
 return {accepted:true}
})
