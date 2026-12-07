export const featurePlans = [
  { id: 'core', name: 'School Core', audience: 'For schools running their own carnivals.', scope: 'Competition setup, registrations, results and school records.' },
  { id: 'plus', name: 'School Plus', audience: 'For schools with busier carnivals and more event-day staff.', scope: 'Everything in Core, plus advanced scheduling, scoring and live updates.' },
  { id: 'district', name: 'District', audience: 'For coordinating entries and meets across schools.', scope: 'Everything in Plus, plus district nomination and hosting workflows.' },
] as const

type Plan = typeof featurePlans[number]['id']
type Feature = { name: string; detail: string; plan: Plan; upcoming?: boolean }
type FeatureGroup = { id: string; name: string; features: Feature[] }

export const featureCatalogue: FeatureGroup[] = [
  { id: 'planning', name: 'Competition planning', features: [
    { name: 'School carnivals', detail: 'Set up athletics, swimming and cross-country competitions with events, age groups and divisions.', plan: 'core' },
    { name: 'Competition presets and copies', detail: 'Add groups of events or start a new draft from an earlier competition.', plan: 'core' },
    { name: 'Eligibility and capacity', detail: 'Configure age cut-offs, entry limits, event capacities and scoring rules.', plan: 'core' },
    { name: 'Timetable builder', detail: 'Build a running order across dates and venues, with breaks and participant clash checks.', plan: 'plus' },
    { name: 'Carnival readiness and delay previews', detail: 'Review missing entries, schedules and scorer coverage, and preview the impact of a venue delay.', plan: 'plus' },
  ] },
  { id: 'school', name: 'School administration and entries', features: [
    { name: 'Student directory and houses', detail: 'Manage student profiles, school houses, year levels, CSV imports and enrolment rollover.', plan: 'core' },
    { name: 'Staff access and Help', detail: 'Invite staff, manage permissions by duty, and open contextual Help in the workspace.', plan: 'core' },
    { name: 'School and student registrations', detail: 'Manage individual and team entries, and let eligible students register through Student Login.', plan: 'core' },
  ] },
  { id: 'event-day', name: 'Event day and live updates', features: [
    { name: 'Heats, lanes and finals', detail: 'Set up rounds, allocate runners, review heat results and confirm finalists.', plan: 'core' },
    { name: 'Time and field result entry', detail: 'Enter times and field marks, review draft results and publish placings.', plan: 'core' },
    { name: 'Scorer assignments and offline scoring', detail: 'Assign scorers and prepare Score Entry before going offline. Review and sync queued marks when connected.', plan: 'plus' },
    { name: 'Bib check-in and marshalling', detail: 'Use QR bib passes and mark students present, called, ready or absent.', plan: 'plus' },
    { name: 'Live scoreboard and announcements', detail: 'Share a running order, house scores and staff updates. Family links show the relevant student’s events.', plan: 'plus' },
    { name: 'Timing CSV import', detail: 'Match times to entries and review them before saving drafts in supported timed rounds.', plan: 'plus' },
    { name: 'Equipment and volunteer roster', detail: 'Assign reporting venues and shifts, check overlapping bookings, and export the roster.', plan: 'district', upcoming: true },
    { name: 'Weather contingency plans', detail: 'Prepare venue changes or delays and publish an approved schedule change with an announcement.', plan: 'district', upcoming: true },
  ] },
  { id: 'results', name: 'Results, records and reporting', features: [
    { name: 'Results and leaderboards', detail: 'Review placings, house points and individual standings from published results.', plan: 'core' },
    { name: 'School and inter-school records', detail: 'Track current and historical records, benchmarks and record certificates.', plan: 'core' },
    { name: 'Student results and records', detail: 'Students can sign in to see their own published results and verified records.', plan: 'core' },
    { name: 'Historical result imports', detail: 'Import verified competition results from previous years.', plan: 'plus' },
    { name: 'Published result corrections', detail: 'Preview scoring changes in supported rounds, record a reason and retain a correction history.', plan: 'plus' },
    { name: 'Sport-specific scoring review', detail: 'Review High Jump countback, relay points and cross-country house totals.', plan: 'plus' },
    { name: 'Season progress', detail: 'Review participation, best performances and season comparisons. Share student history through authorised family links.', plan: 'plus' },
    { name: 'Event Day and results packs', detail: 'Export printable event-day preparation and results reconciliation packs.', plan: 'plus' },
    { name: 'Post-meet report', detail: 'Print participation, published results, records and actual event timing against the schedule.', plan: 'district', upcoming: true },
  ] },
  { id: 'district', name: 'District and multi-school meets', features: [
    { name: 'District qualification exports', detail: 'Review qualifiers and reserves from a published final and export a selection.', plan: 'plus' },
    { name: 'District nomination tracker', detail: 'Track deadlines and consent, promote reserves and record submissions.', plan: 'district' },
    { name: 'District meet entry portal', detail: 'Submit consented nominees to the host, review returned entries, and lock and export accepted start lists.', plan: 'district', upcoming: true },
    { name: 'Shared meet templates', detail: 'Share event rules, eligibility and scoring by code so another school can create a local draft.', plan: 'district', upcoming: true },
  ] },
]
