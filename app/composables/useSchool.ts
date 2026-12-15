type School = {id:string;name:string;logo_path:string|null}
export function useSchool() {
const schoolOptions = useState<School[]>('sst-schools',()=>[])
const schoolId = useState('sst-school-id',()=>'')
const platformAdmin = useState('sst-platform-admin',()=>false)
const membershipRoles = useState<Record<string,string>>('sst-roles',()=>({}))
const schoolRole = computed(()=>platformAdmin.value?'platform_admin':membershipRoles.value[schoolId.value]||'')
  const db = useSupabaseClient()
  async function load() {
    const {data:{user},error} = await db.auth.getUser()
    if(error || !user) {
      platformAdmin.value = false
      membershipRoles.value = {}
      schoolOptions.value = []
      schoolId.value = ''
      if(error) throw error
      return false
    }
    const {data:admin,error:adminError}=await db.rpc('is_platform_admin')
    if(adminError) throw adminError
    platformAdmin.value = admin === true
    membershipRoles.value={}
    if(platformAdmin.value) {
      const {data,error}=await db.from('schools').select('id,name,logo_path').order('name')
      if(error) throw error
      schoolOptions.value=data||[]
    } else {
      const {data,error}=await db.from('school_memberships').select('school_id,role,schools(name,logo_path)').eq('user_id',user.id)
      if(error) throw error
      const memberships=(data||[]).filter((m:any)=>['teacher','school_admin'].includes(m.role))
      schoolOptions.value=memberships.map((m:any)=>({id:m.school_id,name:m.schools?.name||'School',logo_path:m.schools?.logo_path??null}))
      membershipRoles.value=Object.fromEntries(memberships.map((m:any)=>[m.school_id,m.role]))
    }
    if(!schoolOptions.value.some(s=>s.id===schoolId.value)) schoolId.value=schoolOptions.value[0]?.id||''
    return true
  }
  return { schoolOptions,schoolId,platformAdmin,schoolRole,load }
}
