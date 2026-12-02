export const PDF_COLUMNS = ['username', 'first_name', 'last_name'] as const;

export function pdfFieldName(row: number, column: typeof PDF_COLUMNS[number]) {
  return `lw_roster_v1_${row}_${column}`;
}
