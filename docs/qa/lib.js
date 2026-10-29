// Shared building blocks for the Jhamgat QA documents (docx-js).
const fs = require('fs');
const path = require('path');
const {
  Document, Packer, Paragraph, TextRun, HeadingLevel, Table, TableRow, TableCell, WidthType, ShadingType, BorderStyle,
  AlignmentType, ImageRun, PageBreak, TableOfContents, Header, Footer, PageNumber, LevelFormat, TabStopType,
} = require('docx');

const TEAL = '0A8F78', INK = '1D1D1F', GREY = '6E6E73', LIGHT = 'F2F7F6', LINE = 'D2D2D7';
const PAGE_W = 11906, MARGIN = 1134; // A4, 2 cm margins
const CONTENT_W = PAGE_W - 2 * MARGIN; // 9638 DXA

const run = (text, o = {}) => new TextRun({ text, font: 'Arial', size: o.size ?? 21, bold: o.bold, italics: o.italics, color: o.color ?? INK });

/** Paragraph from a string where **bold** parts are bold. */
function rich(text, o = {}) {
  const parts = String(text).split(/(\*\*[^*]+\*\*)/g).filter(Boolean);
  return parts.map((p) => p.startsWith('**') ? run(p.slice(2, -2), { ...o, bold: true }) : run(p, o));
}

const P = (text, o = {}) => new Paragraph({ children: rich(text, o), spacing: { after: o.after ?? 120, line: 300 }, alignment: o.align });
const H1 = (text) => new Paragraph({ heading: HeadingLevel.HEADING_1, children: [run(text, { size: 34, bold: true, color: INK })], spacing: { before: 360, after: 160 }, pageBreakBefore: true });
const H2 = (text) => new Paragraph({ heading: HeadingLevel.HEADING_2, children: [run(text, { size: 27, bold: true, color: TEAL })], spacing: { before: 280, after: 120 } });
const H3 = (text) => new Paragraph({ heading: HeadingLevel.HEADING_3, children: [run(text, { size: 23, bold: true })], spacing: { before: 200, after: 80 } });
const bullets = (items) => items.map((t) => new Paragraph({ numbering: { reference: 'bullets', level: 0 }, children: rich(t), spacing: { after: 70, line: 290 } }));
let numberedCount = 0;
/** A numbered list that starts again at 1 each time. */
const steps = (items) => {
  const ref = `steps${numberedCount++}`;
  STEP_REFS.push(ref);
  return items.map((t) => new Paragraph({ numbering: { reference: ref, level: 0 }, children: rich(t), spacing: { after: 70, line: 290 } }));
};
const STEP_REFS = [];

/** A tinted call-out box (note, warning, tip). */
function note(text, kind = 'note') {
  const fill = { note: 'EEF6F4', warn: 'FFF4E5', danger: 'FDECEF' }[kind];
  const bar = { note: TEAL, warn: 'F5A300', danger: 'E5174B' }[kind];
  return new Table({
    width: { size: CONTENT_W, type: WidthType.DXA },
    columnWidths: [CONTENT_W],
    rows: [new TableRow({ children: [new TableCell({
      width: { size: CONTENT_W, type: WidthType.DXA },
      shading: { type: ShadingType.CLEAR, color: 'auto', fill },
      margins: { top: 120, bottom: 120, left: 200, right: 200 },
      borders: { top: { style: BorderStyle.NONE }, bottom: { style: BorderStyle.NONE }, right: { style: BorderStyle.NONE }, left: { style: BorderStyle.SINGLE, size: 24, color: bar } },
      children: [new Paragraph({ children: rich(text), spacing: { line: 290 } })],
    })] })],
  });
}

/** A table: headers (or null for none) + rows of strings, widths as fractions of the page. */
function table(headers, rows, fractions) {
  const widths = fractions.map((f) => Math.round(f * CONTENT_W));
  widths[widths.length - 1] = CONTENT_W - widths.slice(0, -1).reduce((a, b) => a + b, 0);
  const border = { style: BorderStyle.SINGLE, size: 4, color: LINE };
  const borders = { top: border, bottom: border, left: border, right: border };
  const cell = (text, i, head) => new TableCell({
    width: { size: widths[i], type: WidthType.DXA },
    borders,
    shading: head ? { type: ShadingType.CLEAR, color: 'auto', fill: TEAL } : undefined,
    margins: { top: 70, bottom: 70, left: 110, right: 110 },
    children: String(text).split('\n').map((line) => new Paragraph({ children: rich(line, { size: 19, color: head ? 'FFFFFF' : INK, bold: head || undefined }), spacing: { line: 260 } })),
  });
  return new Table({
    width: { size: CONTENT_W, type: WidthType.DXA },
    columnWidths: widths,
    rows: [
      ...(headers ? [new TableRow({ tableHeader: true, cantSplit: true, children: headers.map((h, i) => cell(h, i, true)) })] : []),
      ...rows.map((r) => new TableRow({ cantSplit: true, children: r.map((c, i) => cell(c, i, false)) })),
    ],
  });
}

function image(file, widthPx, caption) {
  const buf = fs.readFileSync(file);
  // PNG size from the IHDR chunk.
  const w = buf.readUInt32BE(16), h = buf.readUInt32BE(20);
  const width = Math.min(widthPx, 640);
  return [
    new Paragraph({ alignment: AlignmentType.CENTER, spacing: { before: 120, after: 60 }, children: [new ImageRun({ type: 'png', data: buf, transformation: { width, height: Math.round((h / w) * width) } })] }),
    ...(caption ? [new Paragraph({ alignment: AlignmentType.CENTER, spacing: { after: 200 }, children: [run(caption, { size: 18, italics: true, color: GREY })] })] : []),
  ];
}

const spacer = (n = 1) => Array.from({ length: n }, () => new Paragraph({ children: [run('')] }));

function cover({ title, subtitle, audience, version }) {
  const logo = fs.readFileSync(path.join(__dirname, '..', '..', 'brand', 'png', 'jhamgat-app-icon-1024.png'));
  return [
    ...spacer(5),
    new Paragraph({ children: [new ImageRun({ type: 'png', data: logo, transformation: { width: 96, height: 96 } })] }),
    new Paragraph({ spacing: { before: 300 }, children: [run('Jhamgat', { size: 30, bold: true, color: TEAL })] }),
    new Paragraph({ spacing: { before: 120, after: 120 }, children: [run(title, { size: 56, bold: true })] }),
    new Paragraph({ spacing: { after: 400 }, children: [run(subtitle, { size: 26, color: GREY })] }),
    ...spacer(6),
    table(null, [
      ['For', audience], ['App version', version], ['Date', '25 October 2026'], ['Prepared by', 'Jhamgat team'],
    ].map(([a, b]) => [`**${a}**`, b]), [0.28, 0.72]),
  ];
}

function toc() {
  return [
    new Paragraph({ pageBreakBefore: true, children: [run('Contents', { size: 34, bold: true })], spacing: { after: 200 } }),
    new TableOfContents('Contents', { hyperlink: true, headingStyleRange: '1-2' }),
    new Paragraph({ children: [run('Tip: in Word, right-click the contents and choose Update Field if page numbers look out of date.', { size: 17, italics: true, color: GREY })] }),
  ];
}

function build(file, docTitle, children) {
  const doc = new Document({
    creator: 'Jhamgat', title: docTitle,
    features: { updateFields: true },
    styles: {
      default: { document: { run: { font: 'Arial', size: 21 } } },
      paragraphStyles: [
        { id: 'Heading1', name: 'Heading 1', basedOn: 'Normal', next: 'Normal', quickFormat: true, run: { size: 34, bold: true, font: 'Arial' }, paragraph: { spacing: { before: 360, after: 160 }, outlineLevel: 0 } },
        { id: 'Heading2', name: 'Heading 2', basedOn: 'Normal', next: 'Normal', quickFormat: true, run: { size: 27, bold: true, font: 'Arial', color: TEAL }, paragraph: { spacing: { before: 280, after: 120 }, outlineLevel: 1 } },
        { id: 'Heading3', name: 'Heading 3', basedOn: 'Normal', next: 'Normal', quickFormat: true, run: { size: 23, bold: true, font: 'Arial' }, paragraph: { spacing: { before: 200, after: 80 }, outlineLevel: 2 } },
      ],
    },
    numbering: {
      config: [
        { reference: 'bullets', levels: [{ level: 0, format: LevelFormat.BULLET, text: '•', alignment: AlignmentType.LEFT, style: { paragraph: { indent: { left: 540, hanging: 270 } } } }] },
        ...STEP_REFS.map((reference) => ({ reference, levels: [{ level: 0, format: LevelFormat.DECIMAL, text: '%1.', alignment: AlignmentType.LEFT, style: { paragraph: { indent: { left: 540, hanging: 300 } } } }] })),
      ],
    },
    sections: [{
      properties: { page: { size: { width: PAGE_W, height: 16838 }, margin: { top: MARGIN, bottom: MARGIN, left: MARGIN, right: MARGIN } } },
      headers: { default: new Header({ children: [new Paragraph({ alignment: AlignmentType.RIGHT, children: [run(`Jhamgat · ${docTitle}`, { size: 16, color: GREY })] })] }) },
      footers: { default: new Footer({ children: [new Paragraph({ alignment: AlignmentType.CENTER, children: [new TextRun({ children: ['Page ', PageNumber.CURRENT, ' of ', PageNumber.TOTAL_PAGES], font: 'Arial', size: 16, color: GREY })] })] }) },
      children,
    }],
  });
  return Packer.toBuffer(doc).then((b) => fs.writeFileSync(file, b));
}

module.exports = { P, H1, H2, H3, bullets, steps, note, table, image, cover, toc, build, spacer, TEAL, GREY };
