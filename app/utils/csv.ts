export function parseCsvRecords(source: string) {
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
  return records
}
