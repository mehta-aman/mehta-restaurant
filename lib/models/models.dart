enum TableState { available, occupied, billing, cleaning }
enum KotState { newTicket, preparing, ready, served }
enum PaymentType { cash, upi, credit }
enum LedgerType { debit, credit } // debit: bill owes; credit: payment cleared

class RestaurantTable {
  final String id;
  final String tableNumber; // 'T01'..'T10', or custom 'G01', 'O01', etc.
  final String name; // Display name / label e.g. "VIP Window", "Family Table"
  final String section; // Section / Floor e.g. "Indoor AC", "Outdoor Lawn", "Rooftop Terrace"
  final int capacity;
  final TableState status;
  final String? activeOrderId;
  final int guestCount;
  final DateTime? openedAt;
  final bool isEnabled;
  final String? mergedInto; // Master tableNumber if this is a secondary merged table
  final List<String> mergedTables; // Secondary table numbers merged into this master table

  RestaurantTable({
    required this.id,
    required this.tableNumber,
    this.name = '',
    this.section = 'Indoor AC',
    this.capacity = 6,
    this.status = TableState.available,
    this.activeOrderId,
    this.guestCount = 0,
    this.openedAt,
    this.isEnabled = true,
    this.mergedInto,
    this.mergedTables = const [],
  });

  bool get isMergedSecondary => mergedInto != null;
  bool get isMergedMaster => mergedTables.isNotEmpty;
  int get totalCapacity => capacity + (mergedTables.length * 6);
  String get displayTableNumber => isMergedMaster ? '$tableNumber + ${mergedTables.join(" + ")}' : tableNumber;
  String get displayName => (name.trim().isNotEmpty && name.trim() != tableNumber) ? name.trim() : 'Table $tableNumber';
  String get fullLabel => (name.trim().isNotEmpty && name.trim() != tableNumber) ? '$tableNumber ($name)' : 'Table $tableNumber';

  RestaurantTable copyWith({
    String? id,
    String? tableNumber,
    String? name,
    String? section,
    int? capacity,
    TableState? status,
    String? activeOrderId,
    bool clearActiveOrderId = false,
    int? guestCount,
    DateTime? openedAt,
    bool clearOpenedAt = false,
    bool? isEnabled,
    String? mergedInto,
    List<String>? mergedTables,
    bool clearMergedInto = false,
  }) {
    return RestaurantTable(
      id: id ?? this.id,
      tableNumber: tableNumber ?? this.tableNumber,
      name: name ?? this.name,
      section: section ?? this.section,
      capacity: capacity ?? this.capacity,
      status: status ?? this.status,
      activeOrderId: clearActiveOrderId ? null : (activeOrderId ?? this.activeOrderId),
      guestCount: guestCount ?? this.guestCount,
      openedAt: clearOpenedAt ? null : (openedAt ?? this.openedAt),
      isEnabled: isEnabled ?? this.isEnabled,
      mergedInto: clearMergedInto ? null : (mergedInto ?? this.mergedInto),
      mergedTables: mergedTables ?? this.mergedTables,
    );
  }
}

/// Represents a manageable menu collection / category.
class MenuCollection {
  final String id;
  final String name;
  final int displayOrder;
  final bool isActive;

  const MenuCollection({
    required this.id,
    required this.name,
    this.displayOrder = 0,
    this.isActive = true,
  });

  MenuCollection copyWith({
    String? id,
    String? name,
    int? displayOrder,
    bool? isActive,
  }) {
    return MenuCollection(
      id: id ?? this.id,
      name: name ?? this.name,
      displayOrder: displayOrder ?? this.displayOrder,
      isActive: isActive ?? this.isActive,
    );
  }
}

class MenuItem {
  final String id;
  final String name;
  final String sku;
  final double price;
  final String category;
  final bool soldByWeight;
  final bool isPackaged;
  final bool isVeg;
  final bool isAvailable;
  final int stockQuantity; // -1 = Unlimited kitchen prep; >= 0 = physical inventory count
  final int lowStockThreshold; // Default 5
  final String? description;
  final String? imageUrl;

  MenuItem({
    required this.id,
    required this.name,
    required this.sku,
    required this.price,
    required this.category,
    this.soldByWeight = false,
    this.isPackaged = false,
    this.isVeg = true,
    this.isAvailable = true,
    this.stockQuantity = -1,
    this.lowStockThreshold = 5,
    this.description,
    this.imageUrl,
  });

  String get priceLabel => '₹${price.toStringAsFixed(price % 1 == 0 ? 0 : 2)}${soldByWeight ? '/kg' : ''}';

  bool get isStockTracked => !soldByWeight && (isPackaged || stockQuantity >= 0);
  bool get isOutOfStock => isStockTracked && stockQuantity == 0;
  bool get isLowStock => isStockTracked && stockQuantity > 0 && stockQuantity <= lowStockThreshold;

  MenuItem copyWith({
    String? name,
    String? sku,
    double? price,
    String? category,
    bool? soldByWeight,
    bool? isPackaged,
    bool? isVeg,
    bool? isAvailable,
    int? stockQuantity,
    int? lowStockThreshold,
    String? description,
    String? imageUrl,
  }) {
    return MenuItem(
      id: id,
      name: name ?? this.name,
      sku: sku ?? this.sku,
      price: price ?? this.price,
      category: category ?? this.category,
      soldByWeight: soldByWeight ?? this.soldByWeight,
      isPackaged: isPackaged ?? this.isPackaged,
      isVeg: isVeg ?? this.isVeg,
      isAvailable: isAvailable ?? this.isAvailable,
      stockQuantity: stockQuantity ?? this.stockQuantity,
      lowStockThreshold: lowStockThreshold ?? this.lowStockThreshold,
      description: description ?? this.description,
      imageUrl: imageUrl ?? this.imageUrl,
    );
  }
}

/// One weighed portion. Quantity counts identical portions, never grams.
class WeighedPortion {
  final int grams;
  final int paisePerKg;

  const WeighedPortion._(this.grams, this.paisePerKg);

  // Round once to the nearest paise, including half-paise ties.
  int get paise => (grams * paisePerKg + 500) ~/ 1000;
  String get label => '$grams g @ ₹${(paisePerKg / 100).toStringAsFixed(2)}/kg';

  static WeighedPortion? parse(String weight, String rate, {bool kilograms = false}) {
    // Parse decimal strings directly so no binary rounding enters the calculation.
    int? units(String input, int precision) {
      final value = input.trim();
      if (!RegExp(r'^([0-9]+([.][0-9]*)?|[.][0-9]+)$').hasMatch(value)) return null;
      final parts = value.split('.');
      final fraction = parts.length == 2 ? parts.last.replaceFirst(RegExp(r'0+$'), '') : '';
      if (fraction.length > precision) return null;
      return int.tryParse(parts.first + fraction.padRight(precision, '0'));
    }

    final grams = units(weight, kilograms ? 3 : 0);
    final ratePaise = units(rate, 2);
    if (grams == null || ratePaise == null || grams < 1 || ratePaise < 1 ||
        ratePaise >= 10000000000 || grams > 9999999999999 ~/ ratePaise) {
      return null;
    }
    final portion = WeighedPortion._(grams, ratePaise);
    if (portion.paise < 1 || portion.paise >= 10000000000) return null;
    return portion;
  }
}

class OrderItem {
  final String id;
  final String menuItemId;
  final String name;
  final double unitPrice;
  final WeighedPortion? portion;
  int quantity;
  final String? notes;
  KotState kotStatus;

  OrderItem({
    required this.id,
    required this.menuItemId,
    required this.name,
    required this.unitPrice,
    this.portion,
    this.quantity = 1,
    this.notes,
    this.kotStatus = KotState.newTicket,
  });

  double get totalPrice => unitPrice * quantity;

  OrderItem copyWith({int? quantity, KotState? kotStatus}) {
    return OrderItem(
      id: id,
      menuItemId: menuItemId,
      name: name,
      unitPrice: unitPrice,
      portion: portion,
      quantity: quantity ?? this.quantity,
      notes: notes,
      kotStatus: kotStatus ?? this.kotStatus,
    );
  }
}

class Order {
  final String id;
  final String orderNumber;
  final String tableNumber;
  final List<OrderItem> items;
  final double discount;
  final double packagingCharge;
  final bool isTakeaway;
  final double taxRate; // in %
  final String? customerName;
  final String? customerPhone;
  final DateTime createdAt;

  Order({
    required this.id,
    required this.orderNumber,
    required this.tableNumber,
    required this.items,
    this.discount = 0.0,
    this.packagingCharge = 0.0,
    this.isTakeaway = false,
    this.taxRate = 0.0,
    this.customerName,
    this.customerPhone,
    DateTime? createdAt,
  }) : createdAt = createdAt ?? DateTime.now();

  double get subtotal => items.fold(0.0, (sum, item) => sum + item.totalPrice);
  double get taxAmount => ((subtotal + packagingCharge - discount) * taxRate).round() / 100;
  double get grandTotal => ((subtotal + packagingCharge - discount + (taxAmount > 0 ? taxAmount : 0)) * 100).round() / 100;

  Order copyWith({
    String? tableNumber,
    List<OrderItem>? items,
    double? discount,
    double? packagingCharge,
    bool? isTakeaway,
    double? taxRate,
    String? customerName,
    String? customerPhone,
  }) {
    return Order(
      id: id,
      orderNumber: orderNumber,
      tableNumber: tableNumber ?? this.tableNumber,
      items: items ?? this.items,
      discount: discount ?? this.discount,
      packagingCharge: packagingCharge ?? this.packagingCharge,
      isTakeaway: isTakeaway ?? this.isTakeaway,
      taxRate: taxRate ?? this.taxRate,
      customerName: customerName ?? this.customerName,
      customerPhone: customerPhone ?? this.customerPhone,
      createdAt: createdAt,
    );
  }
}

class KitchenTicket {
  final String id;
  final String kotNumber;
  final String orderId;
  final String tableNumber;
  final List<OrderItem> items;
  KotState status;
  final DateTime timestamp;
  bool isRush;

  KitchenTicket({
    required this.id,
    required this.kotNumber,
    required this.orderId,
    required this.tableNumber,
    required this.items,
    this.status = KotState.newTicket,
    DateTime? timestamp,
    this.isRush = false,
  }) : timestamp = timestamp ?? DateTime.now();

  int get elapsedMinutes => DateTime.now().difference(timestamp).inMinutes;
  bool get isDelayed => status != KotState.served && elapsedMinutes >= 15;
  bool get isWarning => status != KotState.served && elapsedMinutes >= 10 && elapsedMinutes < 15;
}

class Customer {
  final String id;
  final String name;
  final String phone;
  final String? notes;

  Customer({
    required this.id,
    required this.name,
    required this.phone,
    this.notes,
  });

  Customer copyWith({
    String? name,
    String? phone,
    String? notes,
  }) {
    return Customer(
      id: id,
      name: name ?? this.name,
      phone: phone ?? this.phone,
      notes: notes ?? this.notes,
    );
  }
}

class LedgerEntry {
  final String id;
  final String customerId;
  final LedgerType type; // debit = owes more; credit = paid back
  final double amount;
  final String referenceType; // 'INVOICE', 'PAYMENT'
  final String referenceNumber;
  final String description;
  final DateTime date;

  LedgerEntry({
    required this.id,
    required this.customerId,
    required this.type,
    required this.amount,
    required this.referenceType,
    required this.referenceNumber,
    required this.description,
    DateTime? date,
  }) : date = date ?? DateTime.now();

  LedgerEntry copyWith({
    LedgerType? type,
    double? amount,
    String? referenceType,
    String? referenceNumber,
    String? description,
    DateTime? date,
  }) {
    return LedgerEntry(
      id: id,
      customerId: customerId,
      type: type ?? this.type,
      amount: amount ?? this.amount,
      referenceType: referenceType ?? this.referenceType,
      referenceNumber: referenceNumber ?? this.referenceNumber,
      description: description ?? this.description,
      date: date ?? this.date,
    );
  }
}

class PayerSplit {
  final String id;
  final String label; // 'Payer 1', 'Payer 2', etc.
  final double amount;
  String paymentMode; // 'UPI', 'Cash', 'Credit'
  bool isPaid;
  String? customerName;
  String? customerPhone;

  PayerSplit({
    required this.id,
    required this.label,
    required this.amount,
    this.paymentMode = 'UPI',
    this.isPaid = false,
    this.customerName,
    this.customerPhone,
  });

  PayerSplit copyWith({
    String? label,
    double? amount,
    String? paymentMode,
    bool? isPaid,
    String? customerName,
    String? customerPhone,
  }) {
    return PayerSplit(
      id: id,
      label: label ?? this.label,
      amount: amount ?? this.amount,
      paymentMode: paymentMode ?? this.paymentMode,
      isPaid: isPaid ?? this.isPaid,
      customerName: customerName ?? this.customerName,
      customerPhone: customerPhone ?? this.customerPhone,
    );
  }
}

class Invoice {
  final String id;
  final String invoiceNumber;
  final String tableNumber;
  final String? customerName;
  final String? customerPhone;
  final List<OrderItem> items;
  final double subtotal;
  final double taxAmount;
  final double grandTotal;
  final double cashPaid;
  final double upiPaid;
  final double creditAmount;
  final DateTime issuedAt;
  final List<PayerSplit>? splits;
  final String? splitSummary;
  final bool isVoided;
  final String? voidReason;

  Invoice({
    required this.id,
    required this.invoiceNumber,
    required this.tableNumber,
    this.customerName,
    this.customerPhone,
    required this.items,
    required this.subtotal,
    required this.taxAmount,
    required this.grandTotal,
    required this.cashPaid,
    required this.upiPaid,
    required this.creditAmount,
    DateTime? issuedAt,
    this.splits,
    this.splitSummary,
    this.isVoided = false,
    this.voidReason,
  }) : issuedAt = issuedAt ?? DateTime.now();

  Invoice copyWith({
    String? invoiceNumber,
    DateTime? issuedAt,
    bool? isVoided,
    String? voidReason,
  }) {
    return Invoice(
      id: id,
      invoiceNumber: invoiceNumber ?? this.invoiceNumber,
      tableNumber: tableNumber,
      customerName: customerName,
      customerPhone: customerPhone,
      items: items,
      subtotal: subtotal,
      taxAmount: taxAmount,
      grandTotal: grandTotal,
      cashPaid: cashPaid,
      upiPaid: upiPaid,
      creditAmount: creditAmount,
      issuedAt: issuedAt ?? this.issuedAt,
      splits: splits,
      splitSummary: splitSummary,
      isVoided: isVoided ?? this.isVoided,
      voidReason: voidReason ?? this.voidReason,
    );
  }

  double get totalPaid => cashPaid + upiPaid;
  double get balanceDue => creditAmount;
  bool get isSplitBill => splits != null && splits!.isNotEmpty;
}

class RestaurantSettings {
  final String id;
  final String restaurantName;
  final String tagline;
  final String address;
  final String phone;
  final String email;
  final bool gstEnabled;
  final String gstin;
  final double taxRate;
  final double serviceChargeRate;
  final String invoicePrefix;
  final int nextInvoiceNumber;
  final String upiId;
  final String upiPayeeName;
  final bool inventoryTrackingEnabled;
  final String receiptFooterNote;
  final int thermalPaperWidth; // 80 or 58 mm
  final bool autoPrintReceipt;

  RestaurantSettings({
    this.id = '',
    this.restaurantName = 'Mehta Restaurant',
    this.tagline = 'Since 1955 • Pure Veg Restaurant & Sweets',
    this.address = 'Main Road, Station Road Market',
    this.phone = '+91 98290 12345',
    this.email = '',
    this.gstEnabled = false,
    this.gstin = '',
    this.taxRate = 5.0,
    this.serviceChargeRate = 0.0,
    this.invoicePrefix = 'MR-',
    this.nextInvoiceNumber = 1001,
    this.upiId = 'mehtarestaurant@okhdfcbank',
    this.upiPayeeName = 'Mehta Restaurant',
    this.inventoryTrackingEnabled = false,
    this.receiptFooterNote = 'Thank you! Visit Again.',
    this.thermalPaperWidth = 80,
    this.autoPrintReceipt = false,
  });

  String generateUpiUri({
    required double amount,
    required String note,
  }) {
    final encodedPn = Uri.encodeComponent(upiPayeeName);
    final encodedNote = Uri.encodeComponent(note);
    final formattedAmt = amount.toStringAsFixed(2);
    return 'upi://pay?pa=$upiId&pn=$encodedPn&am=$formattedAmt&cu=INR&tn=$encodedNote';
  }

  RestaurantSettings copyWith({
    String? id,
    String? restaurantName,
    String? tagline,
    String? address,
    String? phone,
    String? email,
    bool? gstEnabled,
    String? gstin,
    double? taxRate,
    double? serviceChargeRate,
    String? invoicePrefix,
    int? nextInvoiceNumber,
    String? upiId,
    String? upiPayeeName,
    bool? inventoryTrackingEnabled,
    String? receiptFooterNote,
    int? thermalPaperWidth,
    bool? autoPrintReceipt,
  }) {
    return RestaurantSettings(
      id: id ?? this.id,
      restaurantName: restaurantName ?? this.restaurantName,
      tagline: tagline ?? this.tagline,
      address: address ?? this.address,
      phone: phone ?? this.phone,
      email: email ?? this.email,
      gstEnabled: gstEnabled ?? this.gstEnabled,
      gstin: gstin ?? this.gstin,
      taxRate: taxRate ?? this.taxRate,
      serviceChargeRate: serviceChargeRate ?? this.serviceChargeRate,
      invoicePrefix: invoicePrefix ?? this.invoicePrefix,
      nextInvoiceNumber: nextInvoiceNumber ?? this.nextInvoiceNumber,
      upiId: upiId ?? this.upiId,
      upiPayeeName: upiPayeeName ?? this.upiPayeeName,
      inventoryTrackingEnabled: inventoryTrackingEnabled ?? this.inventoryTrackingEnabled,
      receiptFooterNote: receiptFooterNote ?? this.receiptFooterNote,
      thermalPaperWidth: thermalPaperWidth ?? this.thermalPaperWidth,
      autoPrintReceipt: autoPrintReceipt ?? this.autoPrintReceipt,
    );
  }
}

enum StaffRole {
  owner,
  manager,
  cashier,
  waiter,
  kitchen,
}

enum StaffPayType { monthly, daily, hourly }

enum AttendanceStatus { present, halfDay, absent, paidLeave, weekOff }

enum PayrollAdjustmentType { advance, deduction, bonus }

enum PayrollPaymentMode { cash, upi, bank }

enum PayrollRunStatus { draft, paid }

class StaffMember {
  final String id;
  final String name;
  final StaffRole role;
  final String pin; // 4 digits (optional/unused when hasTerminalAccess == false)
  final String avatarIcon;
  final StaffPayType payType;
  final double baseSalary;
  final double overtimeHourlyRate;
  final String phone;
  final bool isActive;
  final DateTime? joinedAt;
  final bool hasTerminalAccess;
  final String designation;
  final String aadhaarNumber;
  final String residentialAddress;
  final String emergencyContact;
  final String notes;

  const StaffMember({
    required this.id,
    required this.name,
    required this.role,
    this.pin = '',
    this.avatarIcon = '👤',
    this.payType = StaffPayType.monthly,
    this.baseSalary = 0.0,
    this.overtimeHourlyRate = 0.0,
    this.phone = '',
    this.isActive = true,
    this.joinedAt,
    this.hasTerminalAccess = true,
    this.designation = '',
    this.aadhaarNumber = '',
    this.residentialAddress = '',
    this.emergencyContact = '',
    this.notes = '',
  });

  String get roleDisplayName {
    switch (role) {
      case StaffRole.owner:
        return 'Owner';
      case StaffRole.manager:
        return 'Manager (Father)';
      case StaffRole.cashier:
        return 'Manager';
      case StaffRole.waiter:
        return 'Waiter';
      case StaffRole.kitchen:
        return 'Kitchen / Helper';
    }
  }

  String get displayTitle =>
      designation.trim().isNotEmpty ? designation.trim() : roleDisplayName;

  String get formattedAadhaar {
    final digits = aadhaarNumber.replaceAll(RegExp(r'\D'), '');
    if (digits.length != 12) return aadhaarNumber.trim();
    return '${digits.substring(0, 4)} ${digits.substring(4, 8)} ${digits.substring(8, 12)}';
  }

  String get maskedAadhaar {
    final digits = aadhaarNumber.replaceAll(RegExp(r'\D'), '');
    if (digits.length == 12) {
      return 'XXXX XXXX ${digits.substring(8, 12)}';
    }
    if (digits.length >= 4) {
      return 'XXXX ${digits.substring(digits.length - 4)}';
    }
    return '';
  }

  String get payTypeLabel {
    switch (payType) {
      case StaffPayType.monthly:
        return 'Monthly';
      case StaffPayType.daily:
        return 'Daily';
      case StaffPayType.hourly:
        return 'Hourly';
    }
  }

  String get payCycleUnit {
    switch (payType) {
      case StaffPayType.monthly:
        return '/mo';
      case StaffPayType.daily:
        return '/day';
      case StaffPayType.hourly:
        return '/hr';
    }
  }

  bool get canEditMenu => role == StaffRole.owner || role == StaffRole.manager;
  bool get canManageSettings => role == StaffRole.owner || role == StaffRole.manager;
  bool get canManagePayroll => role == StaffRole.owner || role == StaffRole.manager;
  bool get canManageAccounts => role == StaffRole.owner || role == StaffRole.manager || role == StaffRole.cashier;
  bool get canBill => role != StaffRole.kitchen;
  bool get canTakeOrders => true;

  StaffMember copyWith({
    String? id,
    String? name,
    StaffRole? role,
    String? pin,
    String? avatarIcon,
    StaffPayType? payType,
    double? baseSalary,
    double? overtimeHourlyRate,
    String? phone,
    bool? isActive,
    DateTime? joinedAt,
    bool? hasTerminalAccess,
    String? designation,
    String? aadhaarNumber,
    String? residentialAddress,
    String? emergencyContact,
    String? notes,
  }) {
    return StaffMember(
      id: id ?? this.id,
      name: name ?? this.name,
      role: role ?? this.role,
      pin: pin ?? this.pin,
      avatarIcon: avatarIcon ?? this.avatarIcon,
      payType: payType ?? this.payType,
      baseSalary: baseSalary ?? this.baseSalary,
      overtimeHourlyRate: overtimeHourlyRate ?? this.overtimeHourlyRate,
      phone: phone ?? this.phone,
      isActive: isActive ?? this.isActive,
      joinedAt: joinedAt ?? this.joinedAt,
      hasTerminalAccess: hasTerminalAccess ?? this.hasTerminalAccess,
      designation: designation ?? this.designation,
      aadhaarNumber: aadhaarNumber ?? this.aadhaarNumber,
      residentialAddress: residentialAddress ?? this.residentialAddress,
      emergencyContact: emergencyContact ?? this.emergencyContact,
      notes: notes ?? this.notes,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'role': role.name,
      'pin': pin,
      'avatarIcon': avatarIcon,
      'payType': payType.name,
      'baseSalary': baseSalary,
      'overtimeHourlyRate': overtimeHourlyRate,
      'phone': phone,
      'isActive': isActive,
      'joinedAt': joinedAt?.toIso8601String(),
      'hasTerminalAccess': hasTerminalAccess,
      'designation': designation,
      'aadhaarNumber': aadhaarNumber,
      'residentialAddress': residentialAddress,
      'emergencyContact': emergencyContact,
      'notes': notes,
    };
  }

  factory StaffMember.fromJson(Map<String, dynamic> json) {
    final roleStr = json['role']?.toString() ?? 'waiter';
    final payTypeStr = json['payType']?.toString() ?? json['pay_type']?.toString() ?? 'monthly';
    final rawAccess = json['hasTerminalAccess'] ?? json['has_terminal_access'];
    return StaffMember(
      id: json['id']?.toString() ?? '',
      name: json['name']?.toString() ?? json['full_name']?.toString() ?? 'Staff Member',
      role: StaffRole.values.firstWhere((r) => r.name == roleStr, orElse: () => StaffRole.waiter),
      pin: json['pin']?.toString() ?? '',
      avatarIcon: json['avatarIcon']?.toString() ?? json['avatar_icon']?.toString() ?? '👤',
      payType: StaffPayType.values.firstWhere((p) => p.name == payTypeStr, orElse: () => StaffPayType.monthly),
      baseSalary: ((json['baseSalary'] ?? json['base_salary'] ?? 0) as num).toDouble(),
      overtimeHourlyRate: ((json['overtimeHourlyRate'] ?? json['overtime_hourly_rate'] ?? 0) as num).toDouble(),
      phone: json['phone']?.toString() ?? '',
      isActive: (json['isActive'] ?? json['is_active'] ?? true) as bool,
      joinedAt: json['joinedAt'] != null
          ? DateTime.tryParse(json['joinedAt'].toString())
          : (json['joined_at'] != null ? DateTime.tryParse(json['joined_at'].toString()) : null),
      hasTerminalAccess: rawAccess is bool ? rawAccess : true,
      designation: json['designation']?.toString() ?? '',
      aadhaarNumber: json['aadhaarNumber']?.toString() ?? json['aadhaar_number']?.toString() ?? '',
      residentialAddress: json['residentialAddress']?.toString() ?? json['residential_address']?.toString() ?? '',
      emergencyContact: json['emergencyContact']?.toString() ?? json['emergency_contact']?.toString() ?? '',
      notes: json['notes']?.toString() ?? '',
    );
  }
}

class StaffAttendanceRecord {
  final String id;
  final String staffId;
  final String dateKey; // YYYY-MM-DD
  final AttendanceStatus status;
  final String shiftName; // 'Full Shift', 'Morning', 'Evening'
  final double hoursWorked;
  final double overtimeHours;
  final String? notes;
  final String? markedBy;

  const StaffAttendanceRecord({
    required this.id,
    required this.staffId,
    required this.dateKey,
    required this.status,
    this.shiftName = 'Full Shift',
    this.hoursWorked = 10.0,
    this.overtimeHours = 0.0,
    this.notes,
    this.markedBy,
  });

  String get periodMonth => dateKey.length >= 7 ? dateKey.substring(0, 7) : '';

  StaffAttendanceRecord copyWith({
    AttendanceStatus? status,
    String? shiftName,
    double? hoursWorked,
    double? overtimeHours,
    String? notes,
    String? markedBy,
  }) {
    return StaffAttendanceRecord(
      id: id,
      staffId: staffId,
      dateKey: dateKey,
      status: status ?? this.status,
      shiftName: shiftName ?? this.shiftName,
      hoursWorked: hoursWorked ?? this.hoursWorked,
      overtimeHours: overtimeHours ?? this.overtimeHours,
      notes: notes ?? this.notes,
      markedBy: markedBy ?? this.markedBy,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'staffId': staffId,
      'dateKey': dateKey,
      'status': status.name,
      'shiftName': shiftName,
      'hoursWorked': hoursWorked,
      'overtimeHours': overtimeHours,
      'notes': notes,
      'markedBy': markedBy,
    };
  }

  factory StaffAttendanceRecord.fromJson(Map<String, dynamic> json) {
    final statusStr = json['status']?.toString() ?? 'present';
    return StaffAttendanceRecord(
      id: json['id']?.toString() ?? '',
      staffId: json['staffId']?.toString() ?? json['staff_id']?.toString() ?? '',
      dateKey: json['dateKey']?.toString() ?? json['attendance_date']?.toString() ?? '',
      status: AttendanceStatus.values.firstWhere((e) => e.name == statusStr, orElse: () => AttendanceStatus.present),
      shiftName: json['shiftName']?.toString() ?? json['shift_name']?.toString() ?? 'Full Shift',
      hoursWorked: ((json['hoursWorked'] ?? json['hours_worked'] ?? 10.0) as num).toDouble(),
      overtimeHours: ((json['overtimeHours'] ?? json['overtime_hours'] ?? 0.0) as num).toDouble(),
      notes: json['notes']?.toString(),
      markedBy: json['markedBy']?.toString() ?? json['marked_by']?.toString(),
    );
  }
}

class StaffAdjustment {
  final String id;
  final String staffId;
  final PayrollAdjustmentType type;
  final double amount;
  final DateTime date;
  final String reason;
  final PayrollPaymentMode paymentMode;
  final bool isSettled;
  final String? settledInPayrollId;

  const StaffAdjustment({
    required this.id,
    required this.staffId,
    required this.type,
    required this.amount,
    required this.date,
    required this.reason,
    this.paymentMode = PayrollPaymentMode.cash,
    this.isSettled = false,
    this.settledInPayrollId,
  });

  String get periodMonth {
    final m = date.month.toString().padLeft(2, '0');
    return '${date.year}-$m';
  }

  StaffAdjustment copyWith({
    PayrollAdjustmentType? type,
    double? amount,
    DateTime? date,
    String? reason,
    PayrollPaymentMode? paymentMode,
    bool? isSettled,
    String? settledInPayrollId,
    bool clearSettledInPayrollId = false,
  }) {
    return StaffAdjustment(
      id: id,
      staffId: staffId,
      type: type ?? this.type,
      amount: amount ?? this.amount,
      date: date ?? this.date,
      reason: reason ?? this.reason,
      paymentMode: paymentMode ?? this.paymentMode,
      isSettled: isSettled ?? this.isSettled,
      settledInPayrollId: clearSettledInPayrollId ? null : (settledInPayrollId ?? this.settledInPayrollId),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'staffId': staffId,
      'type': type.name,
      'amount': amount,
      'date': date.toIso8601String(),
      'reason': reason,
      'paymentMode': paymentMode.name,
      'isSettled': isSettled,
      'settledInPayrollId': settledInPayrollId,
    };
  }

  factory StaffAdjustment.fromJson(Map<String, dynamic> json) {
    final typeStr = json['type']?.toString() ?? json['adjustment_type']?.toString() ?? 'advance';
    final modeStr = json['paymentMode']?.toString() ?? json['payment_mode']?.toString() ?? 'cash';
    return StaffAdjustment(
      id: json['id']?.toString() ?? '',
      staffId: json['staffId']?.toString() ?? json['staff_id']?.toString() ?? '',
      type: PayrollAdjustmentType.values.firstWhere((e) => e.name == typeStr, orElse: () => PayrollAdjustmentType.advance),
      amount: ((json['amount'] ?? 0) as num).toDouble(),
      date: DateTime.tryParse(json['date']?.toString() ?? json['adjustment_date']?.toString() ?? '') ?? DateTime.now(),
      reason: json['reason']?.toString() ?? '',
      paymentMode: PayrollPaymentMode.values.firstWhere((e) => e.name == modeStr, orElse: () => PayrollPaymentMode.cash),
      isSettled: (json['isSettled'] ?? json['is_settled'] ?? false) as bool,
      settledInPayrollId: json['settledInPayrollId']?.toString() ?? json['settled_in_payroll_id']?.toString(),
    );
  }
}

class StaffPayrollEntry {
  final String id;
  final String staffId;
  final String staffName;
  final StaffRole staffRole;
  final String periodMonth; // YYYY-MM
  final StaffPayType payType;
  final double baseSalary;
  final int totalDaysInPeriod;
  final int presentDays;
  final int halfDays;
  final int absentDays;
  final int paidLeaveDays;
  final int weekOffDays;
  final int unmarkedDays;
  final double totalHoursWorked;
  final double overtimeHours;
  final double earnedBasePay;
  final double overtimePay;
  final double bonusAmount;
  final double grossPay;
  final double advanceRecovery;
  final double deductionAmount;
  final double netPay;
  final double carryForwardAdvance;
  double get unappliedDeductions => deductionAmount > grossPay
      ? ((deductionAmount - grossPay) * 100).round() / 100
      : 0.0;
  final PayrollRunStatus status;
  final PayrollPaymentMode paymentMode;
  final DateTime? paidAt;
  final String? paidBy;
  final String? transactionRef;
  final String? notes;

  const StaffPayrollEntry({
    required this.id,
    required this.staffId,
    required this.staffName,
    required this.staffRole,
    required this.periodMonth,
    required this.payType,
    required this.baseSalary,
    required this.totalDaysInPeriod,
    required this.presentDays,
    required this.halfDays,
    required this.absentDays,
    required this.paidLeaveDays,
    required this.weekOffDays,
    this.unmarkedDays = 0,
    this.totalHoursWorked = 0.0,
    required this.overtimeHours,
    required this.earnedBasePay,
    required this.overtimePay,
    required this.bonusAmount,
    required this.grossPay,
    required this.advanceRecovery,
    required this.deductionAmount,
    required this.netPay,
    this.carryForwardAdvance = 0.0,
    this.status = PayrollRunStatus.draft,
    this.paymentMode = PayrollPaymentMode.cash,
    this.paidAt,
    this.paidBy,
    this.transactionRef,
    this.notes,
  });

  double get payableDays => presentDays + paidLeaveDays + weekOffDays + (halfDays * 0.5);

  StaffPayrollEntry copyWith({
    PayrollRunStatus? status,
    PayrollPaymentMode? paymentMode,
    DateTime? paidAt,
    bool clearPaidAt = false,
    String? paidBy,
    String? transactionRef,
    String? notes,
  }) {
    return StaffPayrollEntry(
      id: id,
      staffId: staffId,
      staffName: staffName,
      staffRole: staffRole,
      periodMonth: periodMonth,
      payType: payType,
      baseSalary: baseSalary,
      totalDaysInPeriod: totalDaysInPeriod,
      presentDays: presentDays,
      halfDays: halfDays,
      absentDays: absentDays,
      paidLeaveDays: paidLeaveDays,
      weekOffDays: weekOffDays,
      unmarkedDays: unmarkedDays,
      totalHoursWorked: totalHoursWorked,
      overtimeHours: overtimeHours,
      earnedBasePay: earnedBasePay,
      overtimePay: overtimePay,
      bonusAmount: bonusAmount,
      grossPay: grossPay,
      advanceRecovery: advanceRecovery,
      deductionAmount: deductionAmount,
      netPay: netPay,
      carryForwardAdvance: carryForwardAdvance,
      status: status ?? this.status,
      paymentMode: paymentMode ?? this.paymentMode,
      paidAt: clearPaidAt ? null : (paidAt ?? this.paidAt),
      paidBy: paidBy ?? this.paidBy,
      transactionRef: transactionRef ?? this.transactionRef,
      notes: notes ?? this.notes,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'staffId': staffId,
      'staffName': staffName,
      'staffRole': staffRole.name,
      'periodMonth': periodMonth,
      'payType': payType.name,
      'baseSalary': baseSalary,
      'totalDaysInPeriod': totalDaysInPeriod,
      'presentDays': presentDays,
      'halfDays': halfDays,
      'absentDays': absentDays,
      'paidLeaveDays': paidLeaveDays,
      'weekOffDays': weekOffDays,
      'unmarkedDays': unmarkedDays,
      'totalHoursWorked': totalHoursWorked,
      'overtimeHours': overtimeHours,
      'earnedBasePay': earnedBasePay,
      'overtimePay': overtimePay,
      'bonusAmount': bonusAmount,
      'grossPay': grossPay,
      'advanceRecovery': advanceRecovery,
      'deductionAmount': deductionAmount,
      'netPay': netPay,
      'carryForwardAdvance': carryForwardAdvance,
      'status': status.name,
      'paymentMode': paymentMode.name,
      'paidAt': paidAt?.toIso8601String(),
      'paidBy': paidBy,
      'transactionRef': transactionRef,
      'notes': notes,
    };
  }

  factory StaffPayrollEntry.fromJson(Map<String, dynamic> json) {
    final roleStr = json['staffRole']?.toString() ?? json['staff_role']?.toString() ?? 'waiter';
    final payTypeStr = json['payType']?.toString() ?? json['pay_type']?.toString() ?? 'monthly';
    final statusStr = json['status']?.toString() ?? 'draft';
    final modeStr = json['paymentMode']?.toString() ?? json['payment_mode']?.toString() ?? 'cash';

    return StaffPayrollEntry(
      id: json['id']?.toString() ?? '',
      staffId: json['staffId']?.toString() ?? json['staff_id']?.toString() ?? '',
      staffName: json['staffName']?.toString() ?? json['staff_name']?.toString() ?? '',
      staffRole: StaffRole.values.firstWhere((e) => e.name == roleStr, orElse: () => StaffRole.waiter),
      periodMonth: json['periodMonth']?.toString() ?? json['period_month']?.toString() ?? '',
      payType: StaffPayType.values.firstWhere((e) => e.name == payTypeStr, orElse: () => StaffPayType.monthly),
      baseSalary: ((json['baseSalary'] ?? json['base_salary'] ?? 0) as num).toDouble(),
      totalDaysInPeriod: ((json['totalDaysInPeriod'] ?? json['total_days_in_period'] ?? 30) as num).toInt(),
      presentDays: ((json['presentDays'] ?? json['present_days'] ?? 0) as num).toInt(),
      halfDays: ((json['halfDays'] ?? json['half_days'] ?? 0) as num).toInt(),
      absentDays: ((json['absentDays'] ?? json['absent_days'] ?? 0) as num).toInt(),
      paidLeaveDays: ((json['paidLeaveDays'] ?? json['paid_leave_days'] ?? 0) as num).toInt(),
      weekOffDays: ((json['weekOffDays'] ?? json['week_off_days'] ?? 0) as num).toInt(),
      unmarkedDays: ((json['unmarkedDays'] ?? json['unmarked_days'] ?? 0) as num).toInt(),
      totalHoursWorked: ((json['totalHoursWorked'] ?? json['total_hours_worked'] ?? 0) as num).toDouble(),
      overtimeHours: ((json['overtimeHours'] ?? json['overtime_hours'] ?? 0) as num).toDouble(),
      earnedBasePay: ((json['earnedBasePay'] ?? json['earned_base_pay'] ?? 0) as num).toDouble(),
      overtimePay: ((json['overtimePay'] ?? json['overtime_pay'] ?? 0) as num).toDouble(),
      bonusAmount: ((json['bonusAmount'] ?? json['bonus_amount'] ?? 0) as num).toDouble(),
      grossPay: ((json['grossPay'] ?? json['gross_pay'] ?? 0) as num).toDouble(),
      advanceRecovery: ((json['advanceRecovery'] ?? json['advance_recovery'] ?? 0) as num).toDouble(),
      deductionAmount: ((json['deductionAmount'] ?? json['deduction_amount'] ?? 0) as num).toDouble(),
      netPay: ((json['netPay'] ?? json['net_pay'] ?? 0) as num).toDouble(),
      carryForwardAdvance: ((json['carryForwardAdvance'] ?? json['carry_forward_advance'] ?? 0) as num).toDouble(),
      status: PayrollRunStatus.values.firstWhere((e) => e.name == statusStr, orElse: () => PayrollRunStatus.draft),
      paymentMode: PayrollPaymentMode.values.firstWhere((e) => e.name == modeStr, orElse: () => PayrollPaymentMode.cash),
      paidAt: json['paidAt'] != null
          ? DateTime.tryParse(json['paidAt'].toString())
          : (json['paid_at'] != null ? DateTime.tryParse(json['paid_at'].toString()) : null),
      paidBy: json['paidBy']?.toString() ?? json['paid_by']?.toString(),
      transactionRef: json['transactionRef']?.toString() ?? json['transaction_ref']?.toString(),
      notes: json['notes']?.toString(),
    );
  }
}

// --- DASHBOARD RULES, ROLE PERMISSIONS & GUEST CALL WAITER ---

enum DashboardModule {
  dashboard(0, 'Dashboard', 'Home overview & today stats'),
  tables(1, 'Tables', 'Floor layout, table status & quick order'),
  orders(2, 'Orders / Kitchen', 'Live KOTs, kitchen queue & rush controls'),
  bills(3, 'Bills & Invoices', 'Billing history, receipts & invoice void'),
  customers(4, 'Customers & Khata', 'Credit ledger & customer settlement'),
  menu(5, 'Menu & Guest QR', 'Items, collections & digital guest menu'),
  reports(6, 'Sales Reports', 'GST, daily totals & CSV exports'),
  staff(7, 'Staff & Payroll', 'KYC directory, attendance & salary payouts'),
  suppliers(9, 'Suppliers', 'Vendor contacts, purchase bills & payments'),
  settings(8, 'Settings', 'Store brand, billing tax & cloud setup');

  final int tabIndex;
  final String label;
  final String description;
  const DashboardModule(this.tabIndex, this.label, this.description);
}

enum StaffCapability {
  editMenu('Edit Menu & Collections', 'Add, edit, or delete menu items & categories'),
  manageBills('Bills, Discounts & Voids', 'Issue bills, apply discounts & void/delete invoices'),
  settleKhata('Manage Customers & Khata', 'Add customers and settle pending credit'),
  manageStaff('Manage Staff & Payroll', 'Edit staff KYC, attendance, advances & salaries'),
  manageSettings('Modify Store Settings', 'Change brand details, GST, UPI & table layout'),
  useAi('Use Ask AI Assistant', 'Open Ask AI assistant in the workspace');

  final String label;
  final String description;
  const StaffCapability(this.label, this.description);
}

class RoleRuleSet {
  final Set<DashboardModule> modules;
  final Set<StaffCapability> capabilities;

  const RoleRuleSet({
    required this.modules,
    required this.capabilities,
  });

  RoleRuleSet copyWith({
    Set<DashboardModule>? modules,
    Set<StaffCapability>? capabilities,
  }) {
    return RoleRuleSet(
      modules: modules ?? Set<DashboardModule>.from(this.modules),
      capabilities: capabilities ?? Set<StaffCapability>.from(this.capabilities),
    );
  }

  Map<String, dynamic> toJson() => {
        'modules': modules.map((m) => m.name).toList(),
        'capabilities': capabilities.map((c) => c.name).toList(),
      };

  factory RoleRuleSet.fromJson(Map<String, dynamic> json, RoleRuleSet fallback) {
    final rawMods = json['modules'];
    final rawCaps = json['capabilities'];
    final Set<DashboardModule> mods = rawMods is List
        ? rawMods
            .map((e) => DashboardModule.values.where((m) => m.name == e.toString()).firstOrNull)
            .whereType<DashboardModule>()
            .toSet()
        : Set<DashboardModule>.from(fallback.modules);
    final Set<StaffCapability> caps = rawCaps is List
        ? rawCaps
            .map((e) => StaffCapability.values.where((c) => c.name == e.toString()).firstOrNull)
            .whereType<StaffCapability>()
            .toSet()
        : Set<StaffCapability>.from(fallback.capabilities);
    return RoleRuleSet(modules: mods, capabilities: caps);
  }
}

class RolePermissionsConfig {
  final Map<StaffRole, RoleRuleSet> rulesByRole;

  const RolePermissionsConfig({required this.rulesByRole});

  static RolePermissionsConfig defaults() {
    final allModules = DashboardModule.values.toSet();
    final allCapabilities = StaffCapability.values.toSet();

    return RolePermissionsConfig(
      rulesByRole: {
        StaffRole.owner: RoleRuleSet(modules: allModules, capabilities: allCapabilities),
        StaffRole.manager: RoleRuleSet(modules: allModules, capabilities: allCapabilities),
        StaffRole.cashier: const RoleRuleSet(
          modules: {
            DashboardModule.dashboard,
            DashboardModule.tables,
            DashboardModule.orders,
            DashboardModule.bills,
            DashboardModule.customers,
            DashboardModule.menu,
            DashboardModule.reports,
          },
          capabilities: {
            StaffCapability.manageBills,
            StaffCapability.settleKhata,
            StaffCapability.useAi,
          },
        ),
        StaffRole.waiter: const RoleRuleSet(
          modules: {
            DashboardModule.tables,
            DashboardModule.orders,
            DashboardModule.menu,
          },
          capabilities: {},
        ),
        StaffRole.kitchen: const RoleRuleSet(
          modules: {
            DashboardModule.orders,
          },
          capabilities: {},
        ),
      },
    );
  }

  RoleRuleSet rulesFor(StaffRole role) {
    if (role == StaffRole.owner) {
      return RoleRuleSet(
        modules: DashboardModule.values.toSet(),
        capabilities: StaffCapability.values.toSet(),
      );
    }
    return rulesByRole[role] ?? RolePermissionsConfig.defaults().rulesByRole[role]!;
  }

  bool isModuleAllowed(StaffRole role, DashboardModule module) {
    if (role == StaffRole.owner) return true;
    return rulesFor(role).modules.contains(module);
  }

  bool isTabIndexAllowed(StaffRole role, int tabIndex) {
    if (role == StaffRole.owner) return true;
    return rulesFor(role).modules.any((m) => m.tabIndex == tabIndex);
  }

  int firstAllowedTabIndex(StaffRole role) {
    if (role == StaffRole.owner) return 0;
    final mods = rulesFor(role).modules.toList()..sort((a, b) => a.tabIndex.compareTo(b.tabIndex));
    if (mods.isEmpty) return 1; // Tables fallback
    if (role == StaffRole.waiter && mods.any((m) => m == DashboardModule.tables)) {
      return DashboardModule.tables.tabIndex;
    }
    if (role == StaffRole.kitchen && mods.any((m) => m == DashboardModule.orders)) {
      return DashboardModule.orders.tabIndex;
    }
    return mods.first.tabIndex;
  }

  bool isCapabilityAllowed(StaffRole role, StaffCapability capability) {
    if (role == StaffRole.owner) return true;
    return rulesFor(role).capabilities.contains(capability);
  }

  RolePermissionsConfig withModuleToggled(StaffRole role, DashboardModule module, bool enabled) {
    if (role == StaffRole.owner) return this;
    final current = rulesFor(role);
    final nextMods = Set<DashboardModule>.from(current.modules);
    if (enabled) {
      nextMods.add(module);
    } else {
      nextMods.remove(module);
    }
    // Always guarantee at least 1 tab stays active so dashboard never goes blank
    if (nextMods.isEmpty) nextMods.add(DashboardModule.tables);
    final nextMap = Map<StaffRole, RoleRuleSet>.from(rulesByRole);
    nextMap[role] = current.copyWith(modules: nextMods);
    return RolePermissionsConfig(rulesByRole: nextMap);
  }

  RolePermissionsConfig withCapabilityToggled(StaffRole role, StaffCapability capability, bool enabled) {
    if (role == StaffRole.owner) return this;
    final current = rulesFor(role);
    final nextCaps = Set<StaffCapability>.from(current.capabilities);
    if (enabled) {
      nextCaps.add(capability);
    } else {
      nextCaps.remove(capability);
    }
    final nextMap = Map<StaffRole, RoleRuleSet>.from(rulesByRole);
    nextMap[role] = current.copyWith(capabilities: nextCaps);
    return RolePermissionsConfig(rulesByRole: nextMap);
  }

  Map<String, dynamic> toJson() => {
        for (final entry in rulesByRole.entries) entry.key.name: entry.value.toJson(),
      };

  factory RolePermissionsConfig.fromJson(Map<String, dynamic> json) {
    final def = RolePermissionsConfig.defaults();
    final map = <StaffRole, RoleRuleSet>{};
    for (final role in StaffRole.values) {
      if (role == StaffRole.owner) {
        map[role] = def.rulesByRole[role]!;
        continue;
      }
      final raw = json[role.name];
      if (raw is Map<String, dynamic>) {
        map[role] = RoleRuleSet.fromJson(raw, def.rulesByRole[role]!);
      } else if (raw is Map) {
        map[role] = RoleRuleSet.fromJson(Map<String, dynamic>.from(raw), def.rulesByRole[role]!);
      } else {
        map[role] = def.rulesByRole[role]!;
      }
    }
    return RolePermissionsConfig(rulesByRole: map);
  }
}

enum WaiterCallStatus { pending, acknowledged, completed }

class WaiterCall {
  final String id;
  final String tableNumber;
  final String tableName;
  final String section;
  final String reason;
  final WaiterCallStatus status;
  final DateTime createdAt;
  final String? acknowledgedBy;
  final DateTime? acknowledgedAt;

  const WaiterCall({
    required this.id,
    required this.tableNumber,
    this.tableName = '',
    this.section = '',
    this.reason = 'Need Waiter',
    this.status = WaiterCallStatus.pending,
    required this.createdAt,
    this.acknowledgedBy,
    this.acknowledgedAt,
  });

  bool get isPending => status == WaiterCallStatus.pending;
  bool get isAcknowledged => status == WaiterCallStatus.acknowledged;

  WaiterCall copyWith({
    WaiterCallStatus? status,
    String? acknowledgedBy,
    DateTime? acknowledgedAt,
  }) {
    return WaiterCall(
      id: id,
      tableNumber: tableNumber,
      tableName: tableName,
      section: section,
      reason: reason,
      status: status ?? this.status,
      createdAt: createdAt,
      acknowledgedBy: acknowledgedBy ?? this.acknowledgedBy,
      acknowledgedAt: acknowledgedAt ?? this.acknowledgedAt,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'table_number': tableNumber,
        'table_name': tableName,
        'section': section,
        'reason': reason,
        'status': status.name,
        'created_at': createdAt.toIso8601String(),
        'acknowledged_by': acknowledgedBy,
        'acknowledged_at': acknowledgedAt?.toIso8601String(),
      };

  factory WaiterCall.fromJson(Map<String, dynamic> json) {
    final statusStr = json['status']?.toString() ?? 'pending';
    return WaiterCall(
      id: json['id']?.toString() ?? '',
      tableNumber: json['table_number']?.toString() ?? json['tableNumber']?.toString() ?? '',
      tableName: json['table_name']?.toString() ?? json['tableName']?.toString() ?? '',
      section: json['section']?.toString() ?? '',
      reason: json['reason']?.toString() ?? 'Need Waiter',
      status: WaiterCallStatus.values.firstWhere(
        (s) => s.name == statusStr,
        orElse: () => WaiterCallStatus.pending,
      ),
      createdAt: DateTime.tryParse(
            json['created_at']?.toString() ?? json['createdAt']?.toString() ?? '',
          ) ??
          DateTime.now(),
      acknowledgedBy: json['acknowledged_by']?.toString() ?? json['acknowledgedBy']?.toString(),
      acknowledgedAt: DateTime.tryParse(
        json['acknowledged_at']?.toString() ?? json['acknowledgedAt']?.toString() ?? '',
      ),
    );
  }
}
