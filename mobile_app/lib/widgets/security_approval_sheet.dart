// Widget `SecurityApprovalSheet`: Modal modular para el Escudo de Seguridad multicapa
// (OSV.dev OpenSSF Malicious Packages + YARA-X local + Cuarentena `--ignore-scripts` + Firewall).
// Opera en tres modos:
// 1. `showApprovalModal`: Pausa una descarga o acción riesgosa (`RequiresConfirmation`) y pide
//    confirmación explícita al usuario ("Bloquear y Rechazar" vs "Aceptar Descarga").
// 2. `showWarningsList`: Muestra advertencias leves (`Warning`) que se descargaron automáticamente.
// 3. `showAuditReport`: Presenta el resultado completo del escaneo manual del proyecto.

import 'package:material_ui/material_ui.dart';
import '../src/rust/api/models.dart';
import '../theme/apothecary_theme.dart';

class SecurityApprovalSheet extends StatelessWidget {
  final SecurityScanReport report;
  final bool requireDecision;

  const SecurityApprovalSheet({
    super.key,
    required this.report,
    required this.requireDecision,
  });

  /// Abre el modal bloqueante cuando se detecta malware, coincidencia YARA-X o script riesgoso.
  static Future<bool> showApprovalModal(
    BuildContext context,
    SecurityScanReport report,
  ) async {
    final result = await showModalBottomSheet<bool>(
      context: context,
      isDismissible: false,
      enableDrag: false,
      isScrollControlled: true,
      backgroundColor: ApothecaryColors.bgPanel,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => SizedBox(
        height: MediaQuery.of(context).size.height * 0.78,
        child: SecurityApprovalSheet(report: report, requireDecision: true),
      ),
    );
    return result ?? false;
  }

  /// Abre un reporte informativo para advertencias leves (`Warning`) descargadas automáticamente.
  static Future<void> showWarningsList(
    BuildContext context,
    List<SecurityFinding> warnings,
  ) async {
    final report = SecurityScanReport(
      approvalId: 'warnings',
      verdict: SecurityVerdict.warning,
      command: 'Descarga automática con avisos',
      summary:
          'Se detectaron ${warnings.length} advertencia(s) no críticas; el paquete se descargó automáticamente.',
      findings: warnings,
      packagesChecked: const [],
      scannedFilesCount: 0,
      quarantineApplied: false,
    );
    await showAuditReport(context, report);
  }

  /// Abre el reporte completo del escaneo manual de seguridad del proyecto.
  static Future<void> showAuditReport(
    BuildContext context,
    SecurityScanReport report,
  ) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: ApothecaryColors.bgPanel,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => SizedBox(
        height: MediaQuery.of(context).size.height * 0.72,
        child: SecurityApprovalSheet(report: report, requireDecision: false),
      ),
    );
  }

  Color _verdictColor(SecurityVerdict verdict) {
    switch (verdict) {
      case SecurityVerdict.clean:
        return ApothecaryColors.emerald;
      case SecurityVerdict.warning:
        return ApothecaryColors.amber;
      case SecurityVerdict.requiresConfirmation:
        return ApothecaryColors.coral;
    }
  }

  Color _severityColor(String severity) {
    switch (severity.toLowerCase()) {
      case 'critical':
      case 'high':
        return ApothecaryColors.coral;
      case 'warning':
      case 'medium':
        return ApothecaryColors.amber;
      default:
        return ApothecaryColors.emerald;
    }
  }

  String _layerLabel(String layer) {
    switch (layer.toLowerCase()) {
      case 'osv':
        return 'OSV.DEV';
      case 'yara-x':
        return 'YARA-X';
      case 'quarantine':
        return 'CUARENTENA';
      case 'firewall':
        return 'FIREWALL';
      default:
        return layer.toUpperCase();
    }
  }

  @override
  Widget build(BuildContext context) {
    final accent = _verdictColor(report.verdict);
    final headerTitle = requireDecision
        ? 'Confirmación de Seguridad Requerida'
        : (report.verdict == SecurityVerdict.clean
            ? 'Proyecto Protegido y Limpio'
            : 'Reporte del Escudo de Seguridad');

    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 12, 18, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Container(
              width: 42,
              height: 4,
              decoration: BoxDecoration(
                color: ApothecaryColors.borderHairline,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Icon(
                report.verdict == SecurityVerdict.clean
                    ? Icons.verified_user_rounded
                    : Icons.gpp_maybe_rounded,
                color: accent,
                size: 28,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      headerTitle,
                      style: TextStyle(
                        fontSize: 16.5,
                        fontWeight: FontWeight.w700,
                        color: accent,
                      ),
                    ),
                    const Text(
                      'OSV.dev OpenSSF · YARA-X · Cuarentena & Firewall',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: ApothecaryColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              if (!requireDecision)
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close_rounded),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: ApothecaryColors.bgCanvas,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: ApothecaryColors.borderHairline),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  report.summary,
                  style: const TextStyle(fontSize: 13, height: 1.35),
                ),
                const SizedBox(height: 8),
                SelectableText(
                  report.command,
                  style: ApothecaryTheme.monoStyle(
                    fontSize: 11.5,
                    color: ApothecaryColors.amber,
                  ),
                ),
                if (report.quarantineApplied || report.scannedFilesCount > 0) ...[
                  const SizedBox(height: 6),
                  Text(
                    'Archivos analizados: ${report.scannedFilesCount}'
                    '${report.quarantineApplied ? ' · Cuarentena --ignore-scripts activa' : ''}',
                    style: ApothecaryTheme.monoStyle(
                      fontSize: 11,
                      color: ApothecaryColors.emerald,
                    ),
                  ),
                ],
                if (report.packagesChecked.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    'Paquetes verificados: ${report.packagesChecked.join(', ')}',
                    style: ApothecaryTheme.monoStyle(
                      fontSize: 11,
                      color: ApothecaryColors.textSecondary,
                    ),
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: report.findings.isEmpty
                ? const Center(
                    child: Text(
                      'No se encontraron vulnerabilidades ni firmas maliciosas.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: ApothecaryColors.emerald),
                    ),
                  )
                : ListView.separated(
                    itemCount: report.findings.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (_, idx) {
                      final f = report.findings[idx];
                      final sevColor = _severityColor(f.severity);
                      return Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: ApothecaryColors.bgElevated,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: sevColor),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 7,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: ApothecaryColors.bgCanvas,
                                    borderRadius: BorderRadius.circular(6),
                                    border: Border.all(color: sevColor),
                                  ),
                                  child: Text(
                                    _layerLabel(f.layer),
                                    style: ApothecaryTheme.monoStyle(
                                      fontSize: 10,
                                      color: sevColor,
                                    ).copyWith(fontWeight: FontWeight.w700),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    f.title,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 13,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text(
                              f.detail,
                              style: const TextStyle(
                                fontSize: 12.5,
                                color: ApothecaryColors.textSecondary,
                                height: 1.35,
                              ),
                            ),
                            const SizedBox(height: 4),
                            SelectableText(
                              'Objetivo: ${f.target}',
                              style: ApothecaryTheme.monoStyle(
                                fontSize: 11,
                                color: ApothecaryColors.honey,
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
          ),
          const SizedBox(height: 12),
          if (requireDecision)
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: ApothecaryColors.coral,
                      side: const BorderSide(color: ApothecaryColors.coral),
                      minimumSize: const Size(0, 48),
                    ),
                    onPressed: () => Navigator.pop(context, false),
                    icon: const Icon(Icons.block_rounded, size: 18),
                    label: const Text('Bloquear y Rechazar'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: ApothecaryColors.amber,
                      foregroundColor: ApothecaryColors.bgCanvas,
                      minimumSize: const Size(0, 48),
                    ),
                    onPressed: () => Navigator.pop(context, true),
                    icon: const Icon(Icons.download_done_rounded, size: 18),
                    label: const Text('Aceptar Descarga'),
                  ),
                ),
              ],
            )
          else
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cerrar'),
              ),
            ),
        ],
      ),
    );
  }
}
