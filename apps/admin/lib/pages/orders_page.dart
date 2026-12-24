import 'package:flutter/material.dart';
import 'package:wassilni_core/wassilni_core.dart';

import '../export/report_export.dart';
import '../shell.dart';
import 'order_details_page.dart';

class OrdersPage extends StatefulWidget {
  const OrdersPage({super.key});
  @override
  State<OrdersPage> createState() => _OrdersPageState();
}

class _OrdersPageState extends State<OrdersPage> {
  static const _tabs = [
    (null, 'كل الطلبات'),
    ('new', 'جديدة'),
    ('preparing', 'قيد التجهيز'),
    ('delivering', 'قيد التوصيل'),
    ('done', 'مكتملة'),
    ('cancelled', 'ملغاة'),
  ];
  String? _group;
  String _search = '';

  @override
  Widget build(BuildContext context) {
    return PageFrame(
      title: 'إدارة الطلبات',
      subtitle: 'النظام يدير الطلبات تلقائيًا، وأنت تتدخل عند الحاجة',
      scroll: false,
      actions: [
        SizedBox(
          width: 280,
          child: TextField(
            decoration: const InputDecoration(hintText: 'بحث برقم الطلب أو اسم الزبون أو رقمه', prefixIcon: Icon(Icons.search), isDense: true),
            onChanged: (v) => setState(() => _search = v),
          ),
        ),
      ],
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SizedBox(
          height: 44,
          child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 24), children: [
            for (final (g, label) in _tabs)
              Padding(
                padding: const EdgeInsetsDirectional.only(end: 8),
                child: ChoiceChip(
                  label: Text(label),
                  selected: _group == g,
                  selectedColor: Brand.orange,
                  labelStyle: TextStyle(color: _group == g ? Colors.white : Brand.black, fontWeight: FontWeight.w600),
                  onSelected: (_) => setState(() => _group = g),
                ),
              ),
          ]),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: Live<List<Order>>(
            load: (b) => b.allOrders(statusGroup: _group, search: _search),
            builder: (context, orders) => orders.isEmpty
                ? const Center(child: Text('لا يوجد طلبات'))
                : Padding(
                    padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      Row(children: [
                        Expanded(child: Text('${orders.length} طلب', style: const TextStyle(color: Brand.grey))),
                        ExportMenu(report: () => _ordersDoc(orders, _tabs.firstWhere((t) => t.$1 == _group).$2)),
                      ]),
                      Expanded(child: Card(child: OrdersTable(orders: orders))),
                    ]),
                  ),
          ),
        ),
      ]),
    );
  }
}

ReportDoc _ordersDoc(List<Order> orders, String tab) {
  final now = DateTime.now();
  return ReportDoc(
    title: 'الطلبات: $tab',
    subtitle: 'حتى ${L.dateTime(now)} · ${orders.length} طلب',
    fileName: 'الطلبات ${fileDate(now)}',
    sheets: [
      ReportSheet(
        name: 'الطلبات',
        counts: const {0},
        headers: const ['رقم الطلب', 'العميل', 'المتجر', 'نوع الطلب', 'المبلغ', 'رسوم التوصيل', 'الدفع', 'الحالة', 'الوقت'],
        rows: [
          for (final o in orders)
            [
              o.number,
              o.customerName ?? o.recipientName ?? '-',
              o.storeName ?? L.kind(o.kind),
              o.isParcel ? 'طرد' : L.fulfillment(o.fulfillment),
              o.total,
              o.deliveryFee,
              o.paymentMethod == 'card' ? 'بطاقة' : 'نقدًا',
              L.orderStatus(o.status, kind: o.kind, fulfillment: o.fulfillment),
              L.dateTime(o.createdAt),
            ]
        ],
      ),
    ],
  );
}

class OrdersTable extends StatelessWidget {
  const OrdersTable({super.key, required this.orders});
  final List<Order> orders;

  void _open(BuildContext context, Order o) =>
      Navigator.push(context, MaterialPageRoute(builder: (_) => OrderDetailsPage(orderId: o.id)));

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 1100;
    if (!wide) {
      return ListView.separated(
        itemCount: orders.length,
        separatorBuilder: (_, _) => const Divider(),
        itemBuilder: (context, i) {
          final o = orders[i];
          return ListTile(
            onTap: () => _open(context, o),
            title: Text('#${o.number}  ${o.storeName ?? L.kind(o.kind)}', style: const TextStyle(fontWeight: FontWeight.w700)),
            subtitle: Text('${o.customerName ?? o.recipientName ?? '-'} · ${L.fulfillment(o.fulfillment)} · ${o.scheduledFor != null && !o.isFinished ? 'مجدول لـ ${L.dateTime(o.scheduledFor!)}' : L.ago(o.createdAt)}'),
            trailing: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
              Text(L.money(o.total), style: const TextStyle(fontWeight: FontWeight.w800)),
              StatusChip(o.status, kind: o.kind, fulfillment: o.fulfillment),
            ]),
          );
        },
      );
    }
    return SingleChildScrollView(
      child: SizedBox(
        width: double.infinity,
        child: DataTable(
          showCheckboxColumn: false,
          headingTextStyle: const TextStyle(fontFamily: Brand.font, fontWeight: FontWeight.w800, color: Brand.black),
          columns: const [
            DataColumn(label: Text('رقم الطلب')),
            DataColumn(label: Text('العميل')),
            DataColumn(label: Text('المتجر')),
            DataColumn(label: Text('نوع الطلب')),
            DataColumn(label: Text('المبلغ'), numeric: true),
            DataColumn(label: Text('الدفع')),
            DataColumn(label: Text('الحالة')),
            DataColumn(label: Text('الوقت')),
          ],
          rows: [
            for (final o in orders)
              DataRow(
                onSelectChanged: (_) => _open(context, o),
                cells: [
                  DataCell(Text('#${o.number}', style: const TextStyle(fontWeight: FontWeight.w800))),
                  DataCell(Text(o.customerName ?? o.recipientName ?? '-')),
                  DataCell(Text(o.storeName ?? L.kind(o.kind))),
                  DataCell(Text(o.isParcel ? 'طرد' : L.fulfillment(o.fulfillment))),
                  DataCell(Text(L.money(o.total))),
                  DataCell(Text(o.paymentMethod == 'card' ? 'بطاقة' : 'نقدًا')),
                  DataCell(StatusChip(o.status, kind: o.kind, fulfillment: o.fulfillment)),
                  DataCell(o.scheduledFor != null && !o.isFinished
                      ? Text('مجدول لـ ${L.dateTime(o.scheduledFor!)}',
                          style: const TextStyle(color: Brand.info, fontWeight: FontWeight.w700))
                      : Text(L.dateTime(o.createdAt))),
                ],
              ),
          ],
        ),
      ),
    );
  }
}
