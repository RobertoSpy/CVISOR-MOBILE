import '../../core/api/api.dart';
import '../../core/i18n.dart';
import '../../core/exports/markup.dart';
import '../../core/exports/pdf_document.dart';
import '../student/event_card.dart' show opportunityTypeLabel;
import 'org_b_common.dart' show orgBDate;

PdfExport organizationReportPdf(Map<String, dynamic> report, Dict d) {
  const c = 'orgApp.report', r = 'orgReport';
  final org = asMap(report['organization']), totals = asMap(report['totals']), period = asMap(report['period']);
  String date(dynamic v) => orgBDate(v, 'dd.MM.y', d.locale);
  String join(List<dynamic> values) => values.map((v) => str(v)).where((v) => v.isNotEmpty).join(', ');
  String pct(String part, String whole) => toInt(totals[whole]) > 0 ? '${(toInt(totals[part]) / toInt(totals[whole]) * 100).round()}%' : '—';
  final html = '<p>${exportText(d.t('$c.generated', {'date': date(report['generatedAt'])}))}</p>'
      '<h1>${exportText(d.t('$c.docTitle'))}</h1><p>${exportText(d.t('$c.period', {'from': date(period['from']), 'to': date(period['to'])}))}</p>'
      '<h2>${exportText(d.t('$c.s1'))}</h2>${exportFields([
        (d.t('$c.name'), str(org['legalName'], str(org['name']))), (d.t('$c.legalForm'), org['legalForm']), (d.t('$c.fiscalCode'), org['fiscalCode']),
        (d.t('$c.registerNo'), org['associationRegisterNo']), (d.t('$c.office'), org['registeredOffice']),
        (d.t('$c.rep'), join([org['legalRepName'], org['legalRepTitle']])), (d.t('$c.coordinator'), org['volunteerCoordinator']),
      ])}<h2>${exportText(d.t('$c.s2'))}</h2><p>${exportText(d.t('$c.toFill'))}</p>'
      '<h2>${exportText(d.t('$c.s3'))}</h2>${exportTable([
        d.t('$r.col.event'), d.t('$r.col.date'), d.t('$r.col.type'), d.t('$r.col.applications'), d.t('$r.col.accepted'), d.t('$r.col.attended'),
      ], [for (final e in asList(report['events'])) [e['title'], date(e['day']), opportunityTypeLabel(d, e['type']?.toString()), e['applications'], e['accepted'], e['attended']],
        [d.t('$c.total'), '', '', totals['applications'], totals['accepted'], totals['attended']]])}'
      '<h2>${exportText(d.t('$c.s4'))}</h2>${exportFields([(d.t('$c.volActive'), totals['volunteersActive']), (d.t('$c.volNew'), totals['volunteersJoined'])])}'
      '<h2>${exportText(d.t('$c.s5'))}</h2>${exportFields([
        (d.t('$c.uniqueAttendees'), totals['uniqueAttendees']), (d.t('$c.uniqueApplicants'), totals['uniqueApplicants']), (d.t('$c.confirmed'), totals['attended']),
        (d.t('$r.col.views'), totals['views']), (d.t('$r.col.shares'), totals['shares']),
        (d.t('$c.viewToApply'), pct('applications', 'views')), (d.t('$c.applyToAttend'), pct('attended', 'applications')),
        for (final e in asMap(report['byType']).entries) (opportunityTypeLabel(d, e.key), '${toInt(asMap(e.value)['events'])} · ${toInt(asMap(e.value)['attended'])} ${d.t('$r.col.attended')}'),
        (d.t('$c.faculties'), asList(report['faculties']).map((f) => '${f['faculty']} ${f['people']}').join(', ')),
      ])}<h2>${exportText(d.t('$c.s6'))}</h2><p>${exportText(d.t('$c.toFill'))}</p>'
      '${exportFields([(d.t('$c.drafted'), org['volunteerCoordinator']), (d.t('$c.legalRep'), join([org['legalRepName'], org['legalRepTitle']])), (d.t('$c.signature'), '________________________')])}'
      '<p>${exportText('${d.t('$c.footer')} ${d.t('$r.notes')}')}</p>';
  return PdfExport(title: d.t('$c.docTitle'), filename: 'raport-cvisor-${period['from']}-${period['to']}.pdf', build: () => htmlPdf(html, title: d.t('$c.docTitle'), serif: true));
}
