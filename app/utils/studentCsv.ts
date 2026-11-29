export const studentCsvHeaders = [
  'student_number', 'given_name', 'family_name', 'year_level', 'house',
  'date_of_birth', 'email', 'gender', 'sporting_division'
] as const

type StudentCsvField = typeof studentCsvHeaders[number]
export type StudentCsvRow = Record<StudentCsvField, string> & { line: number }

export function parseStudentCsv(source: string, houses: string[]) {
  const input = source.replace(/^\uFEFF/, '').replace(/\r\n?/g, '\n')
  const records: { cells: string[]; line: number }[] = []
  const field = /(?:"((?:[^"]|"")*)"|([^",\n]*))([,\n]|$)/y
  let cells: string[] = []
  let line = 1
  let recordLine = 1
  while (field.lastIndex < input.length) {
    const match = field.exec(input)
    if (!match) throw new Error(`Line ${line}: invalid CSV quoting`)
    cells.push((match[1]?.replace(/""/g, '"') ?? match[2] ?? '').trim())
    line += match[0].split('\n').length - 1
    if (match[3] !== ',') {
      if (cells.some(Boolean)) records.push({ cells, line: recordLine })
      cells = []
      recordLine = line
    }
  }
  if (cells.length) {
    cells.push('')
    if (cells.some(Boolean)) records.push({ cells, line: recordLine })
  }
  const header = records.shift()?.cells.map(value => value.toLowerCase()) ?? []
  for (const required of studentCsvHeaders.slice(0, 4)) {
    if (!header.includes(required)) throw new Error(`Missing column ${required}`)
  }
  if (new Set(header).size !== header.length || header.some(key => !studentCsvHeaders.includes(key as StudentCsvField))) {
    throw new Error('Use the column names in the template, with each column listed once.')
  }
  if (!records.length || records.length > 2000) throw new Error('Choose a CSV containing 1 to 2,000 students.')

  const seen = new Set<string>()
  const houseNames = new Set(houses.map(name => name.toLowerCase()))
  const errors: string[] = []
  const rows = records.map(({ cells, line }) => {
    const row = Object.fromEntries(studentCsvHeaders.map(key => [key, cells[header.indexOf(key)] ?? ''])) as StudentCsvRow
    row.line = line
    const issues: string[] = []
    if (cells.length !== header.length) issues.push('column count does not match the header')
    if (studentCsvHeaders.slice(0, 4).some(key => !row[key])) issues.push('student number, names and year level are required')
    if (seen.has(row.student_number)) issues.push('duplicate student number in this file')
    seen.add(row.student_number)
    if (row.house && !houseNames.has(row.house.toLowerCase())) issues.push('house does not match a school house')
    if (row.email && !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(row.email)) issues.push('invalid email')
    if (row.date_of_birth) {
      const date = new Date(row.date_of_birth + 'T00:00:00Z')
      if (!/^\d{4}-\d{2}-\d{2}$/.test(row.date_of_birth) || !Number.isFinite(date.getTime()) || date.toISOString().slice(0, 10) !== row.date_of_birth) {
        issues.push('date of birth must be a valid YYYY-MM-DD date')
      }
    }
    if (issues.length) errors.push(`Line ${line}: ${issues.join(', ')}`)
    return row
  })
  return { rows, errors }
}
