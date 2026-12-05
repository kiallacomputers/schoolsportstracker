type WorkspaceSection = {
  label?: string
  links: { label: string; to: string }[]
}

export function useNavigation() {
  const { schoolId, platformAdmin, schoolRole } = useSchool()

  const sections = computed<WorkspaceSection[]>(() => {
    const suffix = schoolId.value ? '?school=' + encodeURIComponent(schoolId.value) : ''
    const groups: WorkspaceSection[] = [{ links: [{ label: 'Overview', to: '/dashboard' }] }]

    if (schoolId.value) {
      groups.push({
        label: 'Competitions',
        links: [
          { label: 'Competitions', to: '/school/competitions' + suffix },
          { label: 'Registrations', to: '/school/registrations' + suffix },
          { label: 'Event Day', to: '/school/race-day' + suffix },
          { label: 'Results', to: '/school/results' + suffix },
          { label: 'School Records', to: '/school/records' + suffix },
        ],
      }, {
        label: 'School',
        links: [
          { label: 'Students', to: '/school/students' + suffix },
          { label: 'Houses', to: '/school/houses' + suffix },
          { label: 'Staff', to: '/school/staff' + suffix },
          ...(platformAdmin.value || schoolRole.value === 'school_admin' ? [
            { label: 'Year Rollover', to: '/school/rollover' + suffix },
            { label: 'Access Scopes', to: '/school/access-scopes' + suffix },
          ] : []),
        ],
      })
    }

    if (platformAdmin.value) {
      groups.push({
        label: 'Platform',
        links: [
          { label: 'Schools', to: '/admin/schools' },
          { label: 'Platform Administrators', to: '/admin/platform-admins' },
          { label: 'Issues & New Features', to: '/admin/issues' },
        ],
      })
    }

    return groups
  })

  return { sections }
}
