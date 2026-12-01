import { PDFDocument, type PDFFont, type PDFPage, rgb, StandardFonts } from 'npm:pdf-lib@1.17.1';

export interface ReportTable {
  title: string;
  subtitle?: string;
  columns: string[];
  rows: string[][];
  totals?: string[];
}

const PAGE_W = 842; // A4 landscape
const PAGE_H = 595;
const MARGIN = 36;
const SIZE = 9;
const LINE = 11;

/** The standard PDF fonts only cover WinAnsi; the rupee sign reads "Rs." (Stage 3 ruling). */
export function pdfSafe(s: string): string {
  return (s ?? '')
    .replace(/₹/g, 'Rs. ')
    .replace(/−/g, '-')
    .replace(/[^\x00-\xFF–—‘’“”•…€™]/g, '?');
}

function wrap(text: string, font: PDFFont, width: number): string[] {
  const words = pdfSafe(text).split(/\s+/).filter((w) => w.length > 0);
  if (words.length === 0) return [''];
  const lines: string[] = [];
  let line = '';
  for (const w of words) {
    const next = line ? `${line} ${w}` : w;
    if (font.widthOfTextAtSize(next, SIZE) <= width) {
      line = next;
    } else {
      if (line) lines.push(line);
      let piece = w;
      while (font.widthOfTextAtSize(piece, SIZE) > width && piece.length > 1) {
        let cut = piece.length - 1;
        while (cut > 1 && font.widthOfTextAtSize(piece.slice(0, cut), SIZE) > width) cut--;
        lines.push(piece.slice(0, cut));
        piece = piece.slice(cut);
      }
      line = piece;
    }
  }
  if (line) lines.push(line);
  return lines;
}

/** A report table as an A4 landscape PDF: title, subtitle, a header row repeated on every page, wrapped cells. */
export async function tablePdf(t: ReportTable, firmName: string): Promise<Uint8Array> {
  const doc = await PDFDocument.create();
  doc.setTitle(pdfSafe(t.title));
  const font = await doc.embedFont(StandardFonts.Helvetica);
  const bold = await doc.embedFont(StandardFonts.HelveticaBold);
  const cols = Math.max(t.columns.length, 1);
  const colW = (PAGE_W - 2 * MARGIN) / cols;

  let page: PDFPage = doc.addPage([PAGE_W, PAGE_H]);
  let y = PAGE_H - MARGIN;

  const drawRow = (cells: string[], f: PDFFont, shade: boolean) => {
    const wrapped = Array.from({ length: cols }, (_, i) => wrap(cells[i] ?? '', f, colW - 6));
    const h = Math.max(...wrapped.map((l) => l.length)) * LINE + 4;
    if (y - h < MARGIN) {
      page = doc.addPage([PAGE_W, PAGE_H]);
      y = PAGE_H - MARGIN;
      drawRow(t.columns, bold, true);
    }
    if (shade) page.drawRectangle({ x: MARGIN, y: y - h, width: PAGE_W - 2 * MARGIN, height: h, color: rgb(0.92, 0.94, 0.97) });
    wrapped.forEach((lines, i) => {
      lines.forEach((l, j) => page.drawText(l, { x: MARGIN + i * colW + 3, y: y - (j + 1) * LINE + 1, size: SIZE, font: f }));
    });
    y -= h;
  };

  page.drawText(pdfSafe(firmName), { x: MARGIN, y: y - 14, size: 14, font: bold });
  y -= 22;
  page.drawText(pdfSafe(t.title), { x: MARGIN, y: y - 12, size: 12, font: bold });
  y -= 16;
  if (t.subtitle) {
    page.drawText(pdfSafe(t.subtitle), { x: MARGIN, y: y - 10, size: 10, font });
    y -= 16;
  }
  y -= 4;
  drawRow(t.columns, bold, true);
  for (const r of t.rows) drawRow(r, font, false);
  if (t.totals) drawRow(t.totals, bold, true);
  if (t.rows.length === 0) page.drawText('No entries in this period.', { x: MARGIN, y: y - 14, size: SIZE, font });
  return await doc.save();
}
