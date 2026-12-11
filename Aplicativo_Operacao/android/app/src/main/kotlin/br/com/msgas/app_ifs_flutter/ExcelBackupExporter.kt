package br.com.msgas.app_ifs_flutter

import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.io.FileOutputStream
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.zip.ZipEntry
import java.util.zip.ZipOutputStream

/**
 * Gerador nativo de planilhas OpenXML (.xlsx) com 4 abas (Resumo, OS, RDS, Placas).
 */
object ExcelBackupExporter {
    private fun limparTextoXml(raw: String): String {
        val limpo = StringBuilder(raw.length.coerceAtMost(32000))
        for (ch in raw) {
            if (limpo.length >= 32000) break
            val code = ch.code
            val valido = code == 0x09 || code == 0x0A || code == 0x0D ||
                (code in 0x20..0xD7FF) || (code in 0xE000..0xFFFD)
            if (!valido) continue
            when (ch) {
                '&' -> limpo.append("&amp;")
                '<' -> limpo.append("&lt;")
                '>' -> limpo.append("&gt;")
                '"' -> limpo.append("&quot;")
                '\'' -> limpo.append("&apos;")
                else -> limpo.append(ch)
            }
        }
        return limpo.toString()
    }

    private fun refColuna(indiceZero: Int): String {
        var n = indiceZero
        val sb = StringBuilder()
        while (n >= 0) {
            val rem = n % 26
            sb.insert(0, ('A'.code + rem).toChar())
            n = (n / 26) - 1
        }
        return sb.toString()
    }

    private fun construirWorksheetXml(
        linhas: List<List<String>>,
        larguras: List<Int>,
        primeiraLinhaCabecalho: Boolean = true,
        congelarCabecalho: Boolean = true
    ): String {
        val sb = StringBuilder()
        sb.append("<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>")
        sb.append("<worksheet xmlns=\"http://schemas.openxmlformats.org/spreadsheetml/2006/main\">")
        if (congelarCabecalho) {
            sb.append("<sheetViews><sheetView workbookViewId=\"0\"><pane ySplit=\"1\" topLeftCell=\"A2\" activePane=\"bottomLeft\" state=\"frozen\"/></sheetView></sheetViews>")
        }
        if (larguras.isNotEmpty()) {
            sb.append("<cols>")
            for ((idx, w) in larguras.withIndex()) {
                val colNum = idx + 1
                sb.append("<col min=\"$colNum\" max=\"$colNum\" width=\"$w\" customWidth=\"1\"/>")
            }
            sb.append("</cols>")
        }
        sb.append("<sheetData>")
        for ((rowIdx, row) in linhas.withIndex()) {
            val rNum = rowIdx + 1
            val isHdr = primeiraLinhaCabecalho && rowIdx == 0
            sb.append("<row r=\"$rNum\"${if (isHdr) " ht=\"24\" customHeight=\"1\"" else ""}>")
            for ((colIdx, cellVal) in row.withIndex()) {
                val ref = "${refColuna(colIdx)}$rNum"
                val style = if (isHdr) 1 else 2
                sb.append("<c r=\"$ref\" s=\"$style\" t=\"inlineStr\"><is><t xml:space=\"preserve\">")
                sb.append(limparTextoXml(cellVal))
                sb.append("</t></is></c>")
            }
            sb.append("</row>")
        }
        sb.append("</sheetData>")
        if (primeiraLinhaCabecalho && linhas.size > 1 && linhas[0].isNotEmpty()) {
            val ultCol = refColuna(linhas[0].size - 1)
            sb.append("<autoFilter ref=\"A1:$ultCol${linhas.size}\"/>")
        }
        sb.append("</worksheet>")
        return sb.toString()
    }

    private fun lerTabelaJson(arr: JSONArray?): List<List<String>> {
        val res = mutableListOf<List<String>>()
        if (arr == null) return res
        for (i in 0 until arr.length()) {
            val sub = arr.optJSONArray(i) ?: continue
            val row = mutableListOf<String>()
            for (j in 0 until sub.length()) {
                row.add(sub.optString(j, ""))
            }
            res.add(row)
        }
        return res
    }

    private fun lerInteirosJson(arr: JSONArray?): List<Int> {
        val res = mutableListOf<Int>()
        if (arr == null) return res
        for (i in 0 until arr.length()) {
            res.add(arr.optInt(i, 20))
        }
        return res
    }

    fun gerarExcelOpenXml(payloadJson: String, pastaDestino: File): Map<String, Any> {
        return try {
            val root = JSONObject(payloadJson)
            val stamp = SimpleDateFormat("yyyy-MM-dd_HHmmss", Locale.US).format(Date())
            val nomeArq = "Historico_MSGAS_$stamp.xlsx"
            if (!pastaDestino.exists()) pastaDestino.mkdirs()
            val destino = File(pastaDestino, nomeArq)

            val resumoRows = lerTabelaJson(root.optJSONArray("resumo"))
            val osRows = lerTabelaJson(root.optJSONArray("os"))
            val rdsRows = lerTabelaJson(root.optJSONArray("rds"))
            val placasRows = lerTabelaJson(root.optJSONArray("placas"))

            val resumoXml = construirWorksheetXml(
                resumoRows,
                lerInteirosJson(root.optJSONArray("largurasResumo")).ifEmpty { listOf(28, 42) },
                primeiraLinhaCabecalho = true,
                congelarCabecalho = false
            )
            val osXml = construirWorksheetXml(
                osRows,
                lerInteirosJson(root.optJSONArray("largurasOs")).ifEmpty { listOf(18, 12, 16, 16, 28) }
            )
            val rdsXml = construirWorksheetXml(
                rdsRows,
                lerInteirosJson(root.optJSONArray("largurasRds")).ifEmpty { listOf(18, 16, 22, 12, 48) }
            )
            val placasXml = construirWorksheetXml(
                placasRows,
                lerInteirosJson(root.optJSONArray("largurasPlacas")).ifEmpty { listOf(18, 16, 24, 28, 36) }
            )

            val contentTypes = """<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">
  <Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>
  <Default Extension="xml" ContentType="application/xml"/>
  <Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>
  <Override PartName="/xl/worksheets/sheet1.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>
  <Override PartName="/xl/worksheets/sheet2.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>
  <Override PartName="/xl/worksheets/sheet3.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>
  <Override PartName="/xl/worksheets/sheet4.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>
  <Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>
</Types>"""

            val rootRels = """<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
  <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/>
</Relationships>"""

            val workbookXml = """<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">
  <sheets>
    <sheet name="Resumo" sheetId="1" r:id="rId1"/>
    <sheet name="OS_Movel" sheetId="2" r:id="rId2"/>
    <sheet name="Medidas_RDS" sheetId="3" r:id="rId3"/>
    <sheet name="Placas" sheetId="4" r:id="rId4"/>
  </sheets>
</workbook>"""

            val workbookRels = """<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
  <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet1.xml"/>
  <Relationship Id="rId2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet2.xml"/>
  <Relationship Id="rId3" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet3.xml"/>
  <Relationship Id="rId4" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet4.xml"/>
  <Relationship Id="rId5" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/>
</Relationships>"""

            val stylesXml = """<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">
  <fonts count="2">
    <font><sz val="11"/><name val="Calibri"/><color rgb="FF0F172A"/></font>
    <font><b/><sz val="11"/><name val="Calibri"/><color rgb="FFFFFFFF"/></font>
  </fonts>
  <fills count="3">
    <fill><patternFill patternType="none"/></fill>
    <fill><patternFill patternType="gray125"/></fill>
    <fill><patternFill patternType="solid"><fgColor rgb="FF062B4E"/></patternFill></fill>
  </fills>
  <borders count="2">
    <border><left/><right/><top/><bottom/><diagonal/></border>
    <border>
      <left style="thin"><color rgb="FFCBD5E1"/></left>
      <right style="thin"><color rgb="FFCBD5E1"/></right>
      <top style="thin"><color rgb="FFCBD5E1"/></top>
      <bottom style="thin"><color rgb="FFCBD5E1"/></bottom>
      <diagonal/>
    </border>
  </borders>
  <cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs>
  <cellXfs count="3">
    <xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/>
    <xf numFmtId="0" fontId="1" fillId="2" borderId="1" xfId="0" applyFont="1" applyFill="1" applyBorder="1" applyAlignment="1"><alignment vertical="center" wrapText="1"/></xf>
    <xf numFmtId="0" fontId="0" fillId="0" borderId="1" xfId="0" applyBorder="1" applyAlignment="1"><alignment vertical="top" wrapText="1"/></xf>
  </cellXfs>
</styleSheet>"""

            ZipOutputStream(FileOutputStream(destino)).use { zos ->
                fun addEntry(path: String, xml: String) {
                    zos.putNextEntry(ZipEntry(path))
                    zos.write(xml.toByteArray(Charsets.UTF_8))
                    zos.closeEntry()
                }
                addEntry("[Content_Types].xml", contentTypes)
                addEntry("_rels/.rels", rootRels)
                addEntry("xl/workbook.xml", workbookXml)
                addEntry("xl/_rels/workbook.xml.rels", workbookRels)
                addEntry("xl/styles.xml", stylesXml)
                addEntry("xl/worksheets/sheet1.xml", resumoXml)
                addEntry("xl/worksheets/sheet2.xml", osXml)
                addEntry("xl/worksheets/sheet3.xml", rdsXml)
                addEntry("xl/worksheets/sheet4.xml", placasXml)
            }

            val totalLinhas = (osRows.size - 1).coerceAtLeast(0) +
                (rdsRows.size - 1).coerceAtLeast(0) +
                (placasRows.size - 1).coerceAtLeast(0)

            mapOf(
                "ok" to true,
                "caminho" to destino.absolutePath,
                "tamanhoBytes" to destino.length(),
                "totalLinhas" to totalLinhas
            )
        } catch (e: Exception) {
            mapOf(
                "ok" to false,
                "erro" to (e.message ?: "Falha ao gerar Excel")
            )
        }
    }
}
