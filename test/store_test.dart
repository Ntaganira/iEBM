import 'package:flutter_test/flutter_test.dart';
import 'package:iebm/data/app_store.dart';
import 'package:iebm/models/models.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  Future<AppStore> signedInStore() async {
    final store = await AppStore.bootstrap();
    expect(store.login('admin', '1234'), isNull);
    return store;
  }

  test('bootstraps demo data and validates credentials', () async {
    final store = await AppStore.bootstrap();
    expect(store.items, isNotEmpty);
    expect(store.customers, isNotEmpty);
    expect(store.sales.length, 2);
    expect(store.sales.where((s) => s.sent).length, 1);

    expect(store.login('admin', 'wrong'), isNotNull);
    expect(store.currentUser, isNull);

    expect(store.login('nobody', '1234'), isNotNull);
    expect(store.currentUser, isNull);

    expect(store.login('ADMIN', '1234'), isNull);
    expect(store.currentUser?.userId, 'admin');

    store.logout();
    expect(store.currentUser, isNull);
  });

  test('creates a sale with VAT, decrements stock and queues it for VSDC', () async {
    final store = await signedInStore();
    final oil = store.items.firstWhere((i) => i.itemCd == 'RW1010101000001');
    final customer = store.customers.firstWhere((c) => c.custNo == '2');
    final stockBefore = oil.stock;

    final sale = store.createSale(
      customer: customer,
      drafts: [SaleDraft(item: oil, qty: 2)],
      pmtTyCd: '01',
      remark: 'Test sale',
    );

    expect(sale.totAmt, 6400);
    expect(sale.totTaxblAmt, 6400);
    expect(sale.totTaxAmt, 976.27);
    expect(sale.taxblAmtB, 6400);
    expect(sale.taxAmtB, 976.27);
    expect(sale.salesSttsCd, '01');
    expect(sale.sent, isFalse);
    expect(sale.items.single.qty, 2);
    expect(sale.items.single.taxTyCd, 'B');
    expect(oil.stock, stockBefore - 2);
    expect(store.sales.first.invcNo, sale.invcNo);
    expect(store.settings.lastSaleInvcNo, sale.invcNo);
  });

  test('sendToRra marks unsent receipts as sent and approved', () async {
    final store = await signedInStore();
    final pendingBefore = store.sales.where((s) => !s.sent).length;
    expect(pendingBefore, greaterThan(0));

    final count = store.sendToRra();

    expect(count, pendingBefore);
    expect(store.sales.every((s) => s.sent), isTrue);
    expect(
      store.sales.where((s) => !s.isCreditNote).every((s) => s.salesSttsCd == '02'),
      isTrue,
    );
    expect(store.sendToRra(), 0);
  });

  test('full credit note restores stock and refunds the original invoice', () async {
    final store = await signedInStore();
    final oil = store.items.firstWhere((i) => i.itemCd == 'RW1010101000001');
    final customer = store.customers.firstWhere((c) => c.custNo == '2');
    final stockBefore = oil.stock;

    final sale = store.createSale(
      customer: customer,
      drafts: [SaleDraft(item: oil, qty: 1)],
    );
    expect(oil.stock, stockBefore - 1);

    final credit = store.issueCreditNote(sale.invcNo);

    expect(credit, isNotNull);
    expect(credit!.rcptTyCd, 'R');
    expect(credit.isCreditNote, isTrue);
    expect(credit.orgInvcNo, sale.invcNo);
    expect(credit.salesSttsCd, '05');
    expect(credit.statusLabel, 'Credit Note');
    expect(credit.totAmt, 3200);
    expect(credit.taxAmtB, 488.14);
    expect(sale.salesSttsCd, '05');
    expect(oil.stock, stockBefore);
    expect(store.sales.first.invcNo, credit.invcNo);
  });

  test('partial credit note leaves the original invoice active', () async {
    final store = await signedInStore();
    final oil = store.items.firstWhere((i) => i.itemCd == 'RW1010101000001');
    final soap = store.items.firstWhere((i) => i.itemCd == 'RW1010102000001');
    final customer = store.customers.firstWhere((c) => c.custNo == '2');
    final oilBefore = oil.stock;

    final sale = store.createSale(
      customer: customer,
      drafts: [
        SaleDraft(item: oil, qty: 3),
        SaleDraft(item: soap, qty: 2),
      ],
    );
    expect(oil.stock, oilBefore - 3);

    final credit = store.issueCreditNote(
      sale.invcNo,
      quantities: {'RW1010101000001': 1},
    );

    expect(credit, isNotNull);
    expect(credit!.totAmt, 3200);
    expect(credit.items.length, 1);
    expect(credit.items.single.qty, 1);
    expect(sale.salesSttsCd, '01');
    expect(oil.stock, oilBefore - 2);
    expect(store.issueCreditNote(sale.invcNo, quantities: {'RW1010101000001': 0}), isNull);
  });

  test('sent invoices cannot be modified or deleted', () async {
    final store = await signedInStore();
    store.sendToRra();
    final sentSale = store.sales.firstWhere((s) => s.sent);
    final customer = store.customers.first;

    final modified = store.modifySale(
      sentSale.invcNo,
      customer: customer,
      pmtTyCd: '02',
      remark: 'Should not apply',
    );

    expect(modified, isFalse);
    expect(store.deleteSale(sentSale.invcNo), isNotNull);
    expect(store.saleByInvc(sentSale.invcNo), isNotNull);
  });

  test('unsent invoices can be modified and deleted with stock restored', () async {
    final store = await signedInStore();
    final oil = store.items.firstWhere((i) => i.itemCd == 'RW1010101000001');
    final customer = store.customers.firstWhere((c) => c.custNo == '2');
    final stockBefore = oil.stock;

    final sale = store.createSale(
      customer: customer,
      drafts: [SaleDraft(item: oil, qty: 2)],
      pmtTyCd: '01',
    );

    expect(
      store.modifySale(
        sale.invcNo,
        customer: store.customers.first,
        pmtTyCd: '02',
        remark: 'Updated',
      ),
      isTrue,
    );
    expect(sale.pmtTyCd, '02');
    expect(sale.remark, 'Updated');
    expect(sale.custTin, 'NA');

    expect(store.deleteSale(sale.invcNo), isNull);
    expect(store.saleByInvc(sale.invcNo), isNull);
    expect(oil.stock, stockBefore);
  });

  test('sale filters apply status, tax type, date and search', () async {
    final store = await signedInStore();
    final approved = store.filterSales(status: 'Approved');
    final pending = store.filterSales(status: 'Pending');

    expect(approved, isNotEmpty);
    expect(approved.every((s) => s.salesSttsCd == '02'), isTrue);
    expect(pending, isNotEmpty);
    expect(pending.every((s) => s.salesSttsCd == '01'), isTrue);

    final mixed = store.filterSales(status: 'Approved', taxType: 'B');
    expect(mixed.every((s) => s.items.any((i) => i.taxTyCd == 'B')), isTrue);

    final byCustomer = store.filterSales(query: 'Kigali Retail');
    expect(byCustomer, isNotEmpty);
    expect(byCustomer.every((s) => s.custNm.contains('Kigali Retail')), isTrue);

    final future = store.filterSales(from: DateTime.now().add(const Duration(days: 30)));
    expect(future, isEmpty);

    final today = store.filterSales(from: DateTime.now(), to: DateTime.now());
    expect(today.length, store.sales.length);
  });

  test('user management enforces uniqueness and protects the active session', () async {
    final store = await signedInStore();

    expect(
      store.addUser(
        AppUser(userId: 'admin', userNm: 'Duplicate', pwd: '1234', role: 'Cashier'),
      ),
      isNotNull,
    );
    expect(
      store.addUser(
        AppUser(userId: 'auditor', userNm: 'Auditor', pwd: 'abcd', role: 'Manager'),
      ),
      isNull,
    );
    expect(store.users.any((u) => u.userId == 'auditor'), isTrue);
    expect(store.deleteUser('admin'), isNotNull);
    expect(store.deleteUser('auditor'), isNull);

    expect(store.changePassword('wrong', 'newpass'), isNotNull);
    expect(store.changePassword('1234', 'newpass'), isNull);
    store.logout();
    expect(store.login('admin', '1234'), isNotNull);
    expect(store.login('admin', 'newpass'), isNull);
  });

  test('customer rules protect the walk-in customer and referenced buyers', () async {
    final store = await signedInStore();

    expect(store.deleteCustomer('1'), isNotNull);
    expect(store.deleteCustomer('2'), isNotNull);
    expect(store.deleteCustomer('3'), isNull);

    expect(
      store.addCustomer(
        Customer(custNo: '9', custTin: '103456789', custNm: 'Duplicate TIN'),
      ),
      isNotNull,
    );
    expect(
      store.addCustomer(Customer(custNo: '9', custTin: 'NA', custNm: 'Another walk-in')),
      isNull,
    );
    expect(store.nextCustomerNo(), '10');
  });

  test('item classification catalog supports search, suggestions and validation', () async {
    final store = await signedInStore();
    expect(store.itemClassifications, isNotEmpty);
    expect(
      store.findItemClassificationByCode('5020230100')?.description,
      'Bottled water',
    );
    expect(store.findItemClassificationByCode('missing'), isNull);

    final results = store.searchItemClassifications('bottled');
    expect(results.first.code, '5020230100');
    expect(
      store.suggestItemClassification('Bottled Water 1L')?.code,
      '5020230100',
    );
    expect(store.suggestItemClassification('zzzz'), isNull);
  });

  test('generates item codes and enforces catalog classification', () async {
    final store = await signedInStore();
    expect(store.nextItemCode(), 'RW1010111000001');

    final invalid = Item(
      itemCd: store.nextItemCode(),
      itemNm: 'Unknown product',
      itemClsCd: '',
      dftPrc: 100,
    );
    expect(store.addItem(invalid), isNotNull);

    final unknownClass = Item(
      itemCd: store.nextItemCode(),
      itemNm: 'Unknown product',
      itemClsCd: '9999999999',
      dftPrc: 100,
    );
    expect(store.addItem(unknownClass), isNotNull);

    final item = Item(
      itemCd: store.nextItemCode(),
      itemNm: 'Bottled Water 1L',
      itemClsCd: '5020230100',
      dftPrc: 500,
      aliases: const ['Amazi', 'eau', 'Amazi', 'Bottled Water 1L'],
    );
    expect(store.addItem(item), isNull);
    final saved = store.items.firstWhere((entry) => entry.itemCd == item.itemCd);
    expect(saved.aliases, ['Amazi', 'eau']);
    expect(store.nextItemCode(), 'RW1010111000002');

    final matches = await store.searchProducts('amazi');
    expect(matches, isNotEmpty);
    expect(matches.first.item.itemCd, item.itemCd);
    expect(matches.first.matchedField, 'Alias');

    await Future<void>.delayed(Duration.zero);
    final reopened = await AppStore.bootstrap();
    final persisted = reopened.items.firstWhere(
      (entry) => entry.itemCd == item.itemCd,
    );
    expect(persisted.aliases, ['Amazi', 'eau']);
    expect(
      reopened.findItemClassificationByCode('5020230100')?.description,
      'Bottled water',
    );
  });

  test('customer updates reject duplicate TINs while preserving the same record', () async {
    final store = await signedInStore();

    expect(
      store.updateCustomer(
        '3',
        Customer(custNo: '3', custTin: '103456789', custNm: 'Duplicate TIN'),
      ),
      isNotNull,
    );
    final unchanged = store.customers.firstWhere((c) => c.custNo == '3');
    expect(unchanged.custNm, 'Nyabugogo Traders');
    expect(unchanged.custTin, '104567890');

    expect(
      store.updateCustomer(
        '3',
        Customer(custNo: '3', custTin: '104567890', custNm: 'Renamed Trader'),
      ),
      isNull,
    );
    expect(
      store.customers.firstWhere((c) => c.custNo == '3').custNm,
      'Renamed Trader',
    );
  });

  test('user updates enforce case-insensitive IDs and signed-in protections', () async {
    final store = await signedInStore();

    expect(
      store.addUser(
        AppUser(userId: 'auditor', userNm: 'Auditor', pwd: 'abcd', role: 'Manager'),
      ),
      isNull,
    );
    expect(
      store.addUser(
        AppUser(userId: 'short', userNm: 'Short', pwd: '123', role: 'Cashier'),
      ),
      isNotNull,
    );
    expect(
      store.updateUser(
        'auditor',
        AppUser(userId: 'ADMIN', userNm: 'Conflicting', pwd: 'abcd', role: 'Manager'),
      ),
      isNotNull,
    );
    expect(
      store.updateUser(
        'admin',
        AppUser(
          userId: 'admin',
          userNm: 'Administrator',
          pwd: '1234',
          role: 'Administrator',
          useYn: false,
        ),
      ),
      isNotNull,
    );
    expect(
      store.updateUser(
        'admin',
        AppUser(userId: 'owner', userNm: 'Owner', pwd: '1234', role: 'Administrator'),
      ),
      isNull,
    );
    expect(store.currentUser?.userId, 'owner');
    store.logout();
    expect(store.login('admin', '1234'), isNotNull);
    expect(store.login('OWNER', '1234'), isNull);
  });

  test('settings and sales persist across restarts', () async {
    final store = await signedInStore();
    store.updateSettings(
      store.settings.copyWith(
        tin: '999888777',
        serverUrl: 'https://sdc.rra.gov.rw',
        bhfNm: 'Kigali Branch',
      ),
    );
    final oil = store.items.firstWhere((i) => i.itemCd == 'RW1010101000001');
    final sale = store.createSale(
      customer: store.customers.first,
      drafts: [SaleDraft(item: oil, qty: 1)],
    );

    final reopened = await AppStore.bootstrap();

    expect(reopened.currentUser?.userId, 'admin');
    expect(reopened.settings.tin, '999888777');
    expect(reopened.settings.serverUrl, 'https://sdc.rra.gov.rw');
    expect(reopened.settings.bhfNm, 'Kigali Branch');
    expect(reopened.saleByInvc(sale.invcNo), isNotNull);
    expect(reopened.sales.length, store.sales.length);
    expect(
      reopened.items.firstWhere((i) => i.itemCd == 'RW1010101000001').stock,
      oil.stock,
    );
  });
}
