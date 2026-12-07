type StaffHelp = {
  title: string
  steps: readonly string[]
  note?: string
}

const registrationHelp: StaffHelp = {
  title: 'Registrations',
  steps: [
    'Select the competition and check that you are working with the right school.',
    'Review the students entered in each event. Add or review entries using the controls available to you.',
    'Check age groups, divisions and entry limits before the competition moves to Event Day.',
  ],
  note: 'If you cannot edit an entry, check the competition stage or ask a School Administrator to review your access.',
}

export const staffHelpByPath: Readonly<Partial<Record<string, StaffHelp>>> = {
  '/dashboard': {
    title: 'Overview',
    steps: [
      'Choose your active school in the workspace menu if you work with more than one school.',
      'Open a recent competition to resume work, or use the menu to open the student, staff or house directory.',
      'Platform Administrators can use Upload school logo to add a PNG or JPEG for the active school.' ,
      'For an event, start in Competitions, check Registrations, enter scores on Event Day, then review Results.',
    ],
  },
  '/school/houses': {
    title: 'Houses',
    steps: [
      'Select the school year to see the correct house rosters.',
      'Open a house to view its details and the students assigned to it.',
      'Use Add house or the edit control if you have permission, then verify the name and colour before saving.',
    ],
  },
  '/admin/schools': {
    title: 'Platform Schools',
    steps: [
      'Open School Plans to assign a tier, mark complimentary access or set an expiry date for an active school.',
      'Use All Schools to manage registered schools or School Requests to review onboarding requests.',
    ],
  },
  '/school/staff': {
    title: 'Staff',
    steps: [
      'Use the Staff directory to find a staff member and view their effective permissions.',
      'If you manage staff, use Staff invitations to send an invitation to their school email address.',
      'Review pending promotions and staff changes before approving or saving them.',
    ],
    note: 'Use Access Scopes to manage the permissions attached to a staff member’s duties.',
  },
  '/school/students': {
    title: 'Students',
    steps: [
      'Select the school year, then use the search, year-level, house or status filters.',
      'Open a student to review their details, or use Add student to create a record.',
      'Open Season progress in a student record. Filter by season or event to review participation, best marks and changes from the previous season.',
      'For a bulk import, use the student CSV controls and review the file before importing.',
    ],
  },
  '/school/competitions': {
    title: 'Creating a competition',
    steps: [
      'Check your active school, then select the + New competition button on the Competitions page.',
      'Enter the competition name, choose a sport and format, and add the date if you know it. Select Choose events.',
      'Select the events you want. Open Groups and divisions to check the age groups, year levels or open group, and the divisions.',
      'Check the event count, select Create draft, then select Confirm save.',
      'Open Carnival readiness and schedule on the competition dashboard to check entries, officials, event setup and clashes. Use Preview a venue delay to compare moves and conflicts before editing the timetable.',
      'Open the draft and review its events and timetable before moving to Registrations. Use Event Day readiness before scoring and Results reconciliation after the competition.',
      'Open a competition in Registrations, Active or Completed to find its Carnival Control Desk. Use the filters to find scheduling, staffing or unpublished results that need attention.',
    ],
    note: 'If you cannot see + New competition, ask a School Administrator to check your competition creation permission.',
  },
  '/school/registrations': registrationHelp,
  '/school/entries': registrationHelp,
  '/school/race-day': {
    title: 'Event Day',
    steps: [
      'Select the competition and day, then use the running order to choose your event and round.',
      'For races with heats, check the lane allocations, save the heat results and confirm the final lineup.',
      'Enter times or field attempts with each participant’s status. Check for unsaved or incomplete rows.',
      'Review placings and publish the results when they are ready to award points. Use Carnival Day to manage bib check-in and the live scoreboard.',
    ],
  },
  '/school/score-entry': {
    title: 'Score Entry',
    steps: [
      'Check your school and the task at the top of the running order before scoring.',
      'For a timed task, use Start and Stop, then Submit time. For a field task, enter each mark in metres and submit the attempt.',
      'Before losing reception, select Prepare offline scoring and keep the same tab. Score normally offline, then reconnect and wait for the pending count to clear.',
    ],
    note: 'Check the device queue for individual marks and results that need review. Other valid marks can still sync. Remove a reviewed device copy only after the results official confirms what should be saved.',
  },
  '/school/carnival-day': {
    title: 'Carnival Day',
    steps: [
      'Choose your competition and event. For marshalling, choose Present, Called, Ready or Absent, then scan a bib or select the student from the roster.',
      'Open Passes beside a student to download their bib QR. The same bib works for their other events in this competition.',
      'If you manage the carnival, enable the Live scoreboard and share its link or open it on a projector.',
      'Post delays, venue changes or marshalling calls in Carnival announcements. Choose Selected event only to limit its audience in family views.',
      'Use Replace link and include season history in Passes when authorised to share the student\'s published history with their family. Replacing or revoking the link invalidates the previous one.',
      'Use Create or replace family link in Passes to share a student?s schedule and results privately. Revoke it if it is sent to the wrong person.',
    ],
    note: 'A family link is valid for seven days. Hiding the scoreboard also hides family views.',
  },
  '/school/results': {
    title: 'Results & Leaderboards',
    steps: [
      'Select a competition, event and round to see the published results.',
      'Check the placings and performances, then review the House leaderboard and Individual championships. Times use minutes, seconds and hundredths and distances and heights are shown in metres.',
      'If results are missing, check that the correct round was published on Event Day.',
      'Open Meet operations to review district qualifiers and export the selected finalists.',
      'Use District nomination overview to find deadlines and pending responses. Open a final to save its shortlist, record family consent, replace a withdrawn qualifier with the next reserve and mark consented nominations submitted.',
      'If you manage results, use Timing CSV to preview and import draft times, or Corrections to preview a published change and record its reason.',
      'Use Sport scoring to review High Jump countback, cross-country team totals and published team-event points.',
    ],
  },
  '/school/records': {
    title: 'School Records',
    steps: [
      'Choose School Record or Inter-School Record, then select the event, age group and division.',
      'Compare the verified record with published performances before confirming a replacement.',
      'Use Enter historical record for a record you can verify, or download the CSV template for a bulk import.',
    ],
  },
  '/school/historical-results': {
    title: 'Historical Results',
    steps: [
      'Select the school that owns the results before choosing a historical results CSV.',
      'Review the competition groups and row counts in the import preview, then import into the selected school.',
      'Select an archived competition and filter by event to check the imported results.',
    ],
  },
  '/school/rollover': {
    title: 'Year Rollover',
    steps: [
      'Select the source school year and check the destination year.',
      'Review the preview for continuing students, graduates and any skipped records before proceeding.',
      'Type the destination year exactly as shown, then run the rollover when the preview is correct.',
    ],
  },
  '/school/report-issue': {
    title: 'Report an issue',
    steps: [
      'Check the active school before submitting a report.',
      'Choose Fault or Suggestion. Add a short title and describe what happened or what you would like changed.',
      'Select Send to platform administrators and wait for the confirmation.',
    ],
    note: 'Avoid including student names, login details or other personal information in a report.',
  },
  '/school/access-scopes': {
    title: 'Access Scopes',
    steps: [
      'Review existing scopes before creating one for a new duty.',
      'Open a scope and check its permissions. Select only the permissions staff need for that duty.',
      'Use Assign scopes to staff to review assignments, then confirm you are working in the correct school before saving.',
    ],
  },
}
