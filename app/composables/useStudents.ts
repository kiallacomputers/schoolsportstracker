export type Student={id:string;student_number:string;given_name:string;family_name:string;email:string|null;date_of_birth:string|null;is_active:boolean;gender:string|null;sporting_division:string|null}
export type Enrolment={id:string;student_id:string;school_year:number;year_level:string;house_id:string|null}
export type House={id:string;name:string;colour:string}
export function useStudents(){
 const db=useSupabaseClient();const {schoolId}=useSchool()
 const students=ref<Student[]>([]),enrolments=ref<Enrolment[]>([]),houses=ref<House[]>([])
 const year=ref(new Date().getFullYear()),loading=ref(false),saving=ref(false),error=ref('')
 const enrolmentMap=computed(()=>new Map(enrolments.value.map(e=>[e.student_id,e])))
 const houseMap=computed(()=>new Map(houses.value.map(h=>[h.id,h])))
 async function loadPages<T>(fetchPage:(from:number,to:number)=>PromiseLike<{data:unknown;error:unknown}>){
  const rows:T[]=[]
  const pageSize=500
  for(let offset=0;;offset+=pageSize){
   const {data,error}=await fetchPage(offset,offset+pageSize-1)
   if(error)throw error
   const page=(data||[]) as T[]
   rows.push(...page)
   if(page.length<pageSize)return rows
  }
 }
 let loadRequest=0
 async function load(){
  const request=++loadRequest
  const id=schoolId.value
  const schoolYear=year.value
  students.value=[];enrolments.value=[];houses.value=[];error.value=''
  if(!id){loading.value=false;return}
  if(!Number.isInteger(schoolYear)||schoolYear<2000||schoolYear>2100){
    loading.value=false;error.value='Choose a school year between 2000 and 2100';return
  }
  loading.value=true;error.value=''
  try{
   const [s,e,h]=await Promise.all([
    loadPages<Student>((from,to)=>db.from('students').select('id,student_number,given_name,family_name,email,date_of_birth,is_active,gender,sporting_division').eq('school_id',id).order('family_name').order('id').range(from,to)),
    loadPages<Enrolment>((from,to)=>db.from('student_enrolments').select('id,student_id,school_year,year_level,house_id').eq('school_id',id).eq('school_year',schoolYear).order('id').range(from,to)),
    db.from('school_houses').select('id,name,colour').eq('school_id',id).order('name')
   ])
   if(h.error)throw h.error
   if(request!==loadRequest||id!==schoolId.value||schoolYear!==year.value)return
   students.value=s;enrolments.value=e;houses.value=(h.data||[]) as House[]
  }catch(e:any){if(request===loadRequest)error.value=e.message||'Unable to load students'}
  finally{if(request===loadRequest)loading.value=false}
 }
 async function save(form:Partial<Student>&{student_number:string;given_name:string;family_name:string},yearLevel:string,houseId:string){
 const id=schoolId.value,schoolYear=year.value,request=loadRequest
 if(!id||loading.value||saving.value||error.value)throw new Error('Reload the student directory before saving')
 if(form.id&&!students.value.some(s=>s.id===form.id))throw new Error('Student is no longer in this directory')
 saving.value=true
 try{const payload={school_id:id,student_number:form.student_number.trim(),given_name:form.given_name.trim(),family_name:form.family_name.trim(),email:form.email?.trim()||null,date_of_birth:form.date_of_birth||null,gender:form.gender||null,sporting_division:form.sporting_division||null,is_active:form.is_active!==false}
 if(!payload.student_number||!payload.given_name||!payload.family_name)throw new Error('Student number and names are required')
 const originalEnrolment=form.id?enrolmentMap.value.get(form.id):undefined
 const result=form.id?await db.from('students').update(payload).eq('id',form.id).eq('school_id',id).select('id').single():await db.from('students').insert(payload).select('id').single()
 if(result.error)throw result.error
 const studentId=result.data.id;const existing=originalEnrolment
 const enrolmentResult=existing?await db.from('student_enrolments').update({year_level:yearLevel,house_id:houseId||null}).eq('id',existing.id).eq('school_id',id):await db.from('student_enrolments').insert({school_id:id,student_id:studentId,school_year:schoolYear,year_level:yearLevel,house_id:houseId||null})
 if(enrolmentResult.error)throw enrolmentResult.error
 if(request===loadRequest)await load()
 return studentId
 }finally{saving.value=false}}
 return {students,enrolments,houses,year,loading,saving,error,enrolmentMap,houseMap,load,save}
}
