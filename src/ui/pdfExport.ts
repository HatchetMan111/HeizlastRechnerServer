/**
 * PDF-Export für den Heizlastbericht.
 * Erstellt einen professionellen PDF-Bericht mit jsPDF + autotable.
 */
import { jsPDF } from 'jspdf'
import autoTable from 'jspdf-autotable'
import type { GebaeudeErgebnis } from '../core/berechnung'
import type { Auslegung } from '../core/heizkoerper'
import type { Projekt } from '../core/model'
import { fmt } from './felder'

export interface PdfErgebnis {
  g: GebaeudeErgebnis
  a: Auslegung
}

const AKZENT: [number, number, number] = [234, 88, 12] // Orange
const TEXT: [number, number, number] = [26, 35, 50]
const LEISE: [number, number, number] = [113, 128, 150]
const FEHLER: [number, number, number] = [220, 38, 38]
const HINWEIS: [number, number, number] = [217, 119, 6]
const OK: [number, number, number] = [22, 163, 74]

const STATUS_LABEL: Record<string, string> = {
  ok: 'OK',
  kein_hk: 'kein HK',
  phiN_fehlt: 'Φ_N fehlt',
  kein_bedarf: 'kein Bedarf',
  unterversorgt: 'unterversorgt',
}

function statusFarbe(status: string): [number, number, number] {
  switch (status) {
    case 'ok': return OK
    case 'unterversorgt': return FEHLER
    default: return HINWEIS
  }
}

export function pdfBerichtHerunterladen(projekt: Projekt, ergebnis: PdfErgebnis) {
  const doc = new jsPDF({ orientation: 'portrait', unit: 'mm', format: 'a4' })
  const pageWidth = doc.internal.pageSize.getWidth()
  const pageHeight = doc.internal.pageSize.getHeight()
  const margin = 18
  let y = margin

  // ---------- Header ----------
  doc.setFillColor(...AKZENT)
  doc.rect(0, 0, pageWidth, 32, 'F')

  doc.setTextColor(255, 255, 255)
  doc.setFontSize(22)
  doc.setFont('helvetica', 'bold')
  doc.text('Heizlastberechnung', margin, 14)

  doc.setFontSize(10)
  doc.setFont('helvetica', 'normal')
  doc.text('DIN EN 12831-1 / DIN/TS 12831-1', margin, 22)

  doc.setFontSize(9)
  doc.text(`Erstellt: ${new Date().toLocaleDateString('de-DE')}`, pageWidth - margin, 14, { align: 'right' })

  y = 42

  // ---------- Projektdaten ----------
  doc.setTextColor(...TEXT)
  doc.setFontSize(14)
  doc.setFont('helvetica', 'bold')
  doc.text(projekt.meta.name || 'Projekt', margin, y)
  y += 7

  doc.setFontSize(9)
  doc.setFont('helvetica', 'normal')
  doc.setTextColor(...LEISE)
  const adresse = [projekt.meta.strasse, `${projekt.meta.plz} ${projekt.meta.ort}`].filter(Boolean).join(', ')
  if (adresse) { doc.text(adresse, margin, y); y += 5 }
  if (projekt.meta.bauherr) { doc.text(`Bauherr: ${projekt.meta.bauherr}`, margin, y); y += 5 }
  if (projekt.meta.bearbeiter) { doc.text(`Bearbeiter: ${projekt.meta.bearbeiter}`, margin, y); y += 5 }
  y += 4

  // ---------- Kennzahlen ----------
  const { g, a } = ergebnis
  const kennzahlen: [string, string][] = [
    ['Gebäudeheizlast Φ_HL', `${fmt(g.phiHL, 0)} W`],
    ['Spez. Heizlast', `${fmt(g.wProM2, 1)} W/m²`],
    ['Wohnfläche', `${fmt(g.wohnflaeche, 0)} m²`],
    ['Norm-Außentemp. θ_e', `${fmt(g.thetaE, 0)} °C`],
    ['Systemvorlauf', a.vorlauf !== null ? `${fmt(a.vorlauf, 1)} °C` : '–'],
    ['Heizkurven-Steilheit', a.steilheit !== null ? fmt(a.steilheit, 2) : '–'],
  ]

  const boxWidth = (pageWidth - margin * 2 - 10) / 3
  kennzahlen.forEach(([label, wert], i) => {
    const col = i % 3
    const row = Math.floor(i / 3)
    const x = margin + col * (boxWidth + 5)
    const ky = y + row * 18

    doc.setFillColor(244, 245, 247)
    doc.roundedRect(x, ky, boxWidth, 15, 2, 2, 'F')

    doc.setFontSize(7)
    doc.setTextColor(...LEISE)
    doc.setFont('helvetica', 'normal')
    doc.text(label, x + 3, ky + 5)

    doc.setFontSize(12)
    doc.setTextColor(...TEXT)
    doc.setFont('helvetica', 'bold')
    doc.text(wert, x + 3, ky + 12)
  })
  y += 40

  // ---------- Raumtabelle ----------
  doc.setFontSize(12)
  doc.setTextColor(...TEXT)
  doc.setFont('helvetica', 'bold')
  doc.text('Raumweise Heizlast & Heizkörper', margin, y)
  y += 6

  const raumZeilen = g.raeume.map((r) => {
    const auslegung = a.raeume.find((ra) => ra.raumId === r.raumId)
    const status = auslegung?.status ?? 'ok'
    const phiN = auslegung?.phiN
    return [
      r.name,
      r.geschoss,
      `${fmt(r.grundflaeche, 1)} m²`,
      `${fmt(r.phiHL, 0)} W`,
      phiN !== null && phiN !== undefined ? `${fmt(phiN, 0)} W` : '–',
      STATUS_LABEL[status] ?? status,
    ]
  })

  autoTable(doc, {
    startY: y,
    margin: { left: margin, right: margin },
    head: [['Raum', 'Geschoss', 'Fläche', 'Heizlast', 'Heizkörper Φ_N', 'Status']],
    body: raumZeilen,
    theme: 'striped',
    headStyles: { fillColor: AKZENT, textColor: [255, 255, 255], fontSize: 8 },
    bodyStyles: { fontSize: 8, textColor: TEXT },
    alternateRowStyles: { fillColor: [250, 251, 252] },
    columnStyles: {
      2: { halign: 'right' },
      3: { halign: 'right' },
      4: { halign: 'right' },
    },
    didParseCell: (data) => {
      if (data.section === 'body' && data.column.index === 5) {
        const status = data.cell.raw as string
        const label = STATUS_LABEL[status] || status
        const kleur = statusFarbe(status)
        data.cell.styles.textColor = kleur
        data.cell.styles.fontStyle = 'bold'
        data.cell.text = [label]
      }
    },
  })

  y = (doc as jsPDF & { lastAutoTable: { finalY: number } }).lastAutoTable.finalY + 10

  // ---------- Heizkurve ----------
  if (a.heizkurve.length > 0) {
    if (y > pageHeight - 60) { doc.addPage(); y = margin }

    doc.setFontSize(12)
    doc.setTextColor(...TEXT)
    doc.setFont('helvetica', 'bold')
    doc.text('Heizkurve', margin, y)
    y += 6

    const hkZeilen = a.heizkurve.map((p) => [
      `${fmt(p.aussen, 0)} °C`,
      `${fmt(p.vorlauf, 1)} °C`,
      `${fmt(p.ruecklauf, 1)} °C`,
    ])

    autoTable(doc, {
      startY: y,
      margin: { left: margin, right: margin },
      head: [['Außentemperatur', 'Vorlauf', 'Rücklauf']],
      body: hkZeilen,
      theme: 'grid',
      headStyles: { fillColor: [74, 85, 104], textColor: [255, 255, 255], fontSize: 8 },
      bodyStyles: { fontSize: 8, halign: 'center' },
      tableWidth: 80,
    })

    y = (doc as jsPDF & { lastAutoTable: { finalY: number } }).lastAutoTable.finalY + 10
  }

  // ---------- Warnungen ----------
  if (a.warnungen.length > 0) {
    if (y > pageHeight - 40) { doc.addPage(); y = margin }

    doc.setFontSize(12)
    doc.setTextColor(...HINWEIS)
    doc.setFont('helvetica', 'bold')
    doc.text('Hinweise', margin, y)
    y += 6

    doc.setFontSize(8)
    doc.setFont('helvetica', 'normal')
    doc.setTextColor(...TEXT)
    a.warnungen.forEach((w) => {
      const lines = doc.splitTextToSize(`• ${w}`, pageWidth - margin * 2 - 4)
      doc.text(lines, margin + 2, y)
      y += lines.length * 4 + 2
    })
  }

  // ---------- Footer auf allen Seiten ----------
  const totalPages = doc.getNumberOfPages()
  for (let i = 1; i <= totalPages; i++) {
    doc.setPage(i)
    doc.setFontSize(7)
    doc.setTextColor(...LEISE)
    doc.setFont('helvetica', 'normal')
    doc.text(
      'Privates Werkzeug – ersetzt keine Fachplanung. Für Fördernachweise Fachbetrieb beauftragen.',
      margin,
      pageHeight - 8,
    )
    doc.text(`Seite ${i} / ${totalPages}`, pageWidth - margin, pageHeight - 8, { align: 'right' })
  }

  // ---------- Download ----------
  const dateiname = `${projekt.meta.name.toLowerCase().replace(/[^a-z0-9äöüß]+/g, '-').replace(/^-|-$/g, '') || 'heizlast'}-bericht.pdf`
  doc.save(dateiname)
}
