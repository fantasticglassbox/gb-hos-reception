import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models/order.dart';
import '../models/room.dart';
import '../services/reception_api.dart';
import '../services/session_store.dart';

class OrdersScreen extends StatefulWidget {
  final int initialTabIndex;

  const OrdersScreen({super.key, this.initialTabIndex = 0});

  @override
  State<OrdersScreen> createState() => _OrdersScreenState();
}

class _OrdersScreenState extends State<OrdersScreen> {
  final _api = ReceptionApi();
  final _sessionStore = SessionStore();

  bool _loading = true;
  String? _error;
  List<Order> _orders = const [];
  List<Room> _rooms = const [];
  int? _hotelId;

  // Filter state
  DateTime? _startDate;
  DateTime? _endDate;
  int? _selectedRoomId;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _endDate = DateTime(now.year, now.month, now.day);
    _startDate = _endDate!.subtract(const Duration(days: 6));
    _loadHotelId();
    _refresh();
  }

  Future<void> _loadHotelId() async {
    final session = await _sessionStore.read();
    if (session?.hotelId != null) {
      setState(() {
        _hotelId = session!.hotelId;
      });
      _loadRooms();
    }
  }

  Future<void> _refresh() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final orders = await _api.getOrders(
        startDate: _startDate,
        endDate: _endDate,
        roomId: _selectedRoomId,
      );
      if (!mounted) return;
      setState(() {
        _orders = orders;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  Future<void> _loadRooms() async {
    if (_hotelId == null) return;
    try {
      final rooms = await _api.getRooms(hotelId: _hotelId);
      if (!mounted) return;
      setState(() {
        _rooms = rooms;
      });
    } catch (e) {
      // Silently fail - rooms filter will just be empty
    }
  }

  String _norm(String s) => s.trim().toLowerCase();

  String _getDisplayStatus(String status) {
    final s = _norm(status);
    if (s == 'pending') return 'New';
    return status.split('_').map((word) {
      if (word.isEmpty) return '';
      return word[0].toUpperCase() + word.substring(1);
    }).join(' ');
  }

  /// Filters orders by tab (status). Date range and room are applied on backend.
  List<Order> _forTab(String tab) {
    final t = _norm(tab);
    return _orders.where((o) {
      final s = _norm(o.status);
      switch (t) {
        case 'all':
          return true;
        case 'new':
          return s == 'pending';
        case 'cancelled':
          return s == 'cancelled';
        case 'completed':
          return s == 'completed';
        case 'in_progress':
          return s == 'confirmed' || s == 'in_progress';
        default:
          return true;
      }
    }).toList(growable: false);
  }

  Color _statusColor(String status) {
    switch (status.toLowerCase()) {
      case 'pending':
        return const Color(0xFFFFB347);
      case 'confirmed':
        return const Color(0xFF3498DB);
      case 'in_progress':
        return const Color(0xFF0E3A6A);
      case 'completed':
        return const Color(0xFF06A77D);
      case 'cancelled':
        return const Color(0xFFE63946);
      default:
        return const Color(0xFF6B7280);
    }
  }

  Widget _ordersList(List<Order> orders) {
    if (orders.isEmpty) {
      return const Center(
        child: Text(
          'No orders',
          style: TextStyle(color: Color(0xFF6B7280)),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _refresh,
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        itemCount: orders.length,
        separatorBuilder: (_, __) => const SizedBox(height: 10),
        itemBuilder: (context, index) {
          final o = orders[index];
          final s = o.status;
          final isPending = s.toLowerCase() == 'pending';
          final isCancelled = s.toLowerCase() == 'cancelled';
          final isInProgress = s.toLowerCase() == 'confirmed' ||
              s.toLowerCase() == 'in_progress';

          return Card(
            child: InkWell(
              onTap: () => _openDetails(o),
              borderRadius: BorderRadius.circular(16),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        CircleAvatar(
                          backgroundColor: _statusColor(s).withOpacity(0.12),
                          foregroundColor: _statusColor(s),
                          radius: 20,
                          child: const Icon(Icons.receipt_long, size: 20),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Order #${o.id}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w900,
                                  color: Color(0xFF1A1A2E),
                                  fontSize: 16,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Room ${o.room?.number ?? o.roomId} • ${_formatCurrency(o.totalAmount)}',
                                style: const TextStyle(
                                  color: Color(0xFF6B7280),
                                  fontWeight: FontWeight.w600,
                                  fontSize: 13,
                                ),
                              ),
                              if (o.createdAt != null) ...[
                                const SizedBox(height: 4),
                                Text(
                                  _formatOrderTime(o.createdAt!),
                                  style: const TextStyle(
                                    color: Color(0xFF6B7280),
                                    fontWeight: FontWeight.w500,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 6),
                          decoration: BoxDecoration(
                            color: _statusColor(s).withOpacity(0.12),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            s.isEmpty ? 'Unknown' : _getDisplayStatus(s),
                            style: TextStyle(
                              color: _statusColor(s),
                              fontWeight: FontWeight.w900,
                              fontSize: 12,
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (o.items.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      const Divider(height: 1),
                      const SizedBox(height: 8),
                      ...o.items.take(3).map((item) {
                        final name = item.menuItem?.name ??
                            item.serviceName ??
                            'Item ${item.id}';
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Container(
                                width: 28,
                                height: 28,
                                decoration: BoxDecoration(
                                  color:
                                      const Color(0xFF0E3A6A).withOpacity(0.10),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Center(
                                  child: Text(
                                    item.quantity.toString(),
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w900,
                                      color: Color(0xFF0E3A6A),
                                      fontSize: 12,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      name,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w800,
                                        color: Color(0xFF1A1A2E),
                                        fontSize: 14,
                                      ),
                                    ),
                                    if (item.modifierOptions.isNotEmpty) ...[
                                      const SizedBox(height: 2),
                                      ...item.modifierOptions.map((modifier) {
                                        final modifierText = modifier
                                                    .priceDelta !=
                                                0
                                            ? '${modifier.name} (${modifier.priceDelta > 0 ? '+' : ''}${_formatCurrency(modifier.priceDelta.abs())})'
                                            : modifier.name;
                                        return Text(
                                          '  • $modifierText',
                                          style: const TextStyle(
                                            color: Color(0xFF6B7280),
                                            fontWeight: FontWeight.w600,
                                            fontSize: 12,
                                          ),
                                        );
                                      }),
                                    ],
                                  ],
                                ),
                              ),
                              Text(
                                _formatCurrency(item.price * item.quantity),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  color: Color(0xFF1A1A2E),
                                  fontSize: 14,
                                ),
                              ),
                            ],
                          ),
                        );
                      }),
                      if (o.items.length > 3) ...[
                        const SizedBox(height: 4),
                        Text(
                          '+ ${o.items.length - 3} more item${o.items.length - 3 > 1 ? 's' : ''}',
                          style: const TextStyle(
                            color: Color(0xFF6B7280),
                            fontWeight: FontWeight.w600,
                            fontSize: 12,
                            fontStyle: FontStyle.italic,
                          ),
                        ),
                      ],
                    ],
                    if (isPending || isCancelled || isInProgress) ...[
                      const SizedBox(height: 12),
                      const Divider(height: 1),
                      const SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          if (isPending) ...[
                            OutlinedButton(
                              onPressed: () => _setStatus(o, 'cancelled'),
                              child: const Text('Cancel'),
                            ),
                            const SizedBox(width: 8),
                            FilledButton(
                              onPressed: () => _setStatus(o, 'confirmed'),
                              child: const Text('Accept'),
                            ),
                          ] else if (isInProgress) ...[
                            FilledButton(
                              onPressed: () => _setStatus(o, 'completed'),
                              child: const Text('Complete'),
                            ),
                          ] else if (isCancelled) ...[
                            Text(
                              'Cancelled',
                              style: TextStyle(
                                color: _statusColor('cancelled'),
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _setStatus(Order order, String status) async {
    try {
      await _api.updateOrderStatus(order.id, status);
      if (!mounted) return;
      setState(() {
        _orders = _orders
            .map((o) => o.id == order.id ? o.copyWith(status: status) : o)
            .toList(growable: false);
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Order #${order.id} → $status'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed: $e'),
          backgroundColor: const Color(0xFFE63946),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  String _formatCurrency(num amount) {
    // Format as Indonesian Rupiah with no decimals
    final formatted = amount.toStringAsFixed(0).replaceAllMapped(
          RegExp(r'(\d)(?=(\d{3})+(?!\d))'),
          (Match m) => '${m[1]},',
        );
    return 'Rp $formatted';
  }

  String _formatOrderTime(DateTime dateTime) {
    final now = DateTime.now();
    final difference = now.difference(dateTime);

    // If less than 1 minute ago
    if (difference.inMinutes < 1) {
      return 'Just now';
    }
    // If less than 1 hour ago
    if (difference.inHours < 1) {
      return '${difference.inMinutes}m ago';
    }
    // If today
    if (dateTime.year == now.year &&
        dateTime.month == now.month &&
        dateTime.day == now.day) {
      return DateFormat('hh:mm a').format(dateTime);
    }
    // If yesterday
    final yesterday = now.subtract(const Duration(days: 1));
    if (dateTime.year == yesterday.year &&
        dateTime.month == yesterday.month &&
        dateTime.day == yesterday.day) {
      return 'Yesterday ${DateFormat('hh:mm a').format(dateTime)}';
    }
    // Otherwise, show full date
    return DateFormat('MMM dd, yyyy • hh:mm a').format(dateTime);
  }

  String _money(double v) => _formatCurrency(v);

  Widget _buildDetailActions(Order order) {
    final status = order.status.toLowerCase();
    final isPending = status == 'pending';
    final isInProgress = status == 'confirmed' || status == 'in_progress';

    // In Progress: only show Complete button
    if (isInProgress) {
      return SizedBox(
        width: double.infinity,
        child: FilledButton(
          onPressed: () {
            Navigator.pop(context);
            _setStatus(order, 'completed');
          },
          child: const Text('Complete'),
        ),
      );
    }

    // Pending: show Cancel and Accept
    if (isPending) {
      return Row(
        children: [
          Expanded(
            child: OutlinedButton(
              onPressed: () {
                Navigator.pop(context);
                _setStatus(order, 'cancelled');
              },
              child: const Text('Cancel'),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: FilledButton(
              onPressed: () {
                Navigator.pop(context);
                _setStatus(order, 'confirmed');
              },
              child: const Text('Accept'),
            ),
          ),
        ],
      );
    }

    // Completed or Cancelled: no actions
    return const SizedBox.shrink();
  }

  void _openDetails(Order order) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => Container(
        height: MediaQuery.of(context).size.height * 0.78,
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.only(
            topLeft: Radius.circular(24),
            topRight: Radius.circular(24),
          ),
        ),
        child: Column(
          children: [
            Container(
              margin: const EdgeInsets.only(top: 10),
              width: 46,
              height: 4,
              decoration: BoxDecoration(
                color: const Color(0xFFE5E7EB),
                borderRadius: BorderRadius.circular(999),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 14, 18, 10),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Order #${order.id}',
                      style: const TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 18,
                        color: Color(0xFF1A1A2E),
                      ),
                    ),
                  ),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: _statusColor(order.status).withOpacity(0.12),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      _getDisplayStatus(order.status),
                      style: TextStyle(
                        color: _statusColor(order.status),
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.hotel, size: 18, color: Color(0xFF6B7280)),
                      const SizedBox(width: 8),
                      Text(
                        'Room ${order.room?.number ?? order.roomId}',
                        style: const TextStyle(
                          color: Color(0xFF6B7280),
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const Spacer(),
                      Text(
                        _formatCurrency(order.totalAmount),
                        style: const TextStyle(
                          color: Color(0xFF1A1A2E),
                          fontWeight: FontWeight.w900,
                          fontSize: 16,
                        ),
                      ),
                    ],
                  ),
                  if (order.createdAt != null) ...[
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        const Icon(Icons.access_time,
                            size: 16, color: Color(0xFF6B7280)),
                        const SizedBox(width: 6),
                        Text(
                          _formatOrderTime(order.createdAt!),
                          style: const TextStyle(
                            color: Color(0xFF6B7280),
                            fontWeight: FontWeight.w600,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 12),
            Expanded(
              child: ListView.separated(
                padding: const EdgeInsets.fromLTRB(18, 8, 18, 18),
                itemCount: order.items.length,
                separatorBuilder: (_, __) => const Divider(height: 18),
                itemBuilder: (context, index) {
                  final item = order.items[index];
                  // Prefer menu item name, fallback to service name, then item ID
                  final name = item.menuItem?.name ??
                      item.serviceName ??
                      'Item ${item.id}';

                  // Calculate total price including modifier deltas
                  double itemTotal = item.price;
                  if (item.modifierOptions.isNotEmpty) {
                    final modifierTotal = item.modifierOptions
                        .fold(0.0, (sum, mod) => sum + mod.priceDelta);
                    itemTotal += modifierTotal * item.quantity;
                  }

                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            width: 34,
                            height: 34,
                            decoration: BoxDecoration(
                              color: const Color(0xFF0E3A6A).withOpacity(0.10),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Center(
                              child: Text(
                                item.quantity.toString(),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w900,
                                  color: Color(0xFF0E3A6A),
                                  fontSize: 14,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  name,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w900,
                                    color: Color(0xFF1A1A2E),
                                    fontSize: 15,
                                  ),
                                ),
                                // Display modifier options if they exist
                                if (item.modifierOptions.isNotEmpty) ...[
                                  const SizedBox(height: 6),
                                  ...item.modifierOptions.map((modifier) {
                                    final modifierText = modifier.priceDelta !=
                                            0
                                        ? '${modifier.name} (${modifier.priceDelta > 0 ? '+' : ''}${_formatCurrency(modifier.priceDelta)})'
                                        : modifier.name;
                                    return Padding(
                                      padding: const EdgeInsets.only(bottom: 3),
                                      child: Row(
                                        children: [
                                          const Text(
                                            '  • ',
                                            style: TextStyle(
                                              color: Color(0xFF6B7280),
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                          Expanded(
                                            child: Text(
                                              modifierText,
                                              style: const TextStyle(
                                                color: Color(0xFF6B7280),
                                                fontWeight: FontWeight.w600,
                                                fontSize: 13,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    );
                                  }),
                                ],
                                if (item.notes.trim().isNotEmpty) ...[
                                  const SizedBox(height: 6),
                                  Container(
                                    padding: const EdgeInsets.all(8),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFF3F4F6),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Row(
                                      children: [
                                        const Icon(
                                          Icons.note,
                                          size: 16,
                                          color: Color(0xFF6B7280),
                                        ),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: Text(
                                            item.notes,
                                            style: const TextStyle(
                                              color: Color(0xFF6B7280),
                                              fontWeight: FontWeight.w600,
                                              fontSize: 13,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          const SizedBox(width: 12),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(
                                _formatCurrency(itemTotal),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w900,
                                  color: Color(0xFF1A1A2E),
                                  fontSize: 15,
                                ),
                              ),
                              if (item.quantity > 1)
                                Text(
                                  '${_formatCurrency(itemTotal / item.quantity)} each',
                                  style: const TextStyle(
                                    color: Color(0xFF6B7280),
                                    fontWeight: FontWeight.w600,
                                    fontSize: 11,
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ],
                  );
                },
              ),
            ),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 10, 18, 14),
                child: _buildDetailActions(order),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showFilters() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => Container(
        height: MediaQuery.of(context).size.height * 0.6,
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.only(
            topLeft: Radius.circular(24),
            topRight: Radius.circular(24),
          ),
        ),
        child: Column(
          children: [
            Container(
              margin: const EdgeInsets.only(top: 10),
              width: 46,
              height: 4,
              decoration: BoxDecoration(
                color: const Color(0xFFE5E7EB),
                borderRadius: BorderRadius.circular(999),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(20),
              child: Row(
                children: [
                  const Text(
                    'Filters',
                    style: TextStyle(
                      fontWeight: FontWeight.w900,
                      fontSize: 20,
                      color: Color(0xFF1A1A2E),
                    ),
                  ),
                  const Spacer(),
                  TextButton(
                    onPressed: () {
                      setState(() {
                        _startDate = null;
                        _endDate = null;
                        _selectedRoomId = null;
                      });
                      Navigator.pop(context);
                    },
                    child: const Text('Clear All'),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                children: [
                  // Date Range Filter
                  const Text(
                    'Date Range',
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 16,
                      color: Color(0xFF1A1A2E),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () async {
                            final date = await showDatePicker(
                              context: context,
                              initialDate: _startDate ?? DateTime.now(),
                              firstDate: DateTime(2020),
                              lastDate: DateTime.now(),
                            );
                            if (date != null) {
                              setState(() {
                                _startDate = date;
                              });
                            }
                          },
                          icon: const Icon(Icons.calendar_today, size: 18),
                          label: Text(
                            _startDate != null
                                ? DateFormat('MMM dd, yyyy').format(_startDate!)
                                : 'Start Date',
                            style: TextStyle(
                              color: _startDate != null
                                  ? const Color(0xFF1A1A2E)
                                  : const Color(0xFF6B7280),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () async {
                            final date = await showDatePicker(
                              context: context,
                              initialDate: _endDate ?? DateTime.now(),
                              firstDate: _startDate ?? DateTime(2020),
                              lastDate: DateTime.now(),
                            );
                            if (date != null) {
                              setState(() {
                                _endDate = date;
                              });
                            }
                          },
                          icon: const Icon(Icons.calendar_today, size: 18),
                          label: Text(
                            _endDate != null
                                ? DateFormat('MMM dd, yyyy').format(_endDate!)
                                : 'End Date',
                            style: TextStyle(
                              color: _endDate != null
                                  ? const Color(0xFF1A1A2E)
                                  : const Color(0xFF6B7280),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),
                  // Room Filter
                  const Text(
                    'Room',
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 16,
                      color: Color(0xFF1A1A2E),
                    ),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<int>(
                    value: _selectedRoomId,
                    decoration: InputDecoration(
                      labelText: 'Select Room',
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                    ),
                    items: [
                      const DropdownMenuItem<int>(
                        value: null,
                        child: Text('All Rooms'),
                      ),
                      ..._rooms.map((room) {
                        return DropdownMenuItem<int>(
                          value: room.id,
                          child: Text('Room ${room.number}'),
                        );
                      }),
                    ],
                    onChanged: (value) {
                      setState(() {
                        _selectedRoomId = value;
                      });
                    },
                  ),
                  const SizedBox(height: 24),
                ],
              ),
            ),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: () {
                      Navigator.pop(context);
                    },
                    child: const Text('Apply Filters'),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  bool get _hasActiveFilters {
    return _startDate != null || _endDate != null || _selectedRoomId != null;
  }

  int get _pendingOrderCount {
    return _orders.where((o) => o.status.toLowerCase() == 'pending').length;
  }

  Widget _buildTitleWithBadge(String title, int count) {
    if (count <= 0) {
      return Text(
        title,
        style: const TextStyle(fontWeight: FontWeight.w800),
      );
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          title,
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
        const SizedBox(width: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: const Color(0xFFE63946),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text(
            count > 99 ? '99+' : count.toString(),
            style: const TextStyle(
              color: Colors.white,
              fontSize: 12,
              fontWeight: FontWeight.w900,
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 5,
      initialIndex: widget.initialTabIndex,
      child: Scaffold(
        appBar: AppBar(
          title: _buildTitleWithBadge('Orders', _pendingOrderCount),
          actions: [
            Stack(
              children: [
                IconButton(
                  onPressed: _showFilters,
                  icon: const Icon(Icons.filter_list),
                  tooltip: 'Filters',
                ),
                if (_hasActiveFilters)
                  Positioned(
                    right: 8,
                    top: 8,
                    child: Container(
                      width: 8,
                      height: 8,
                      decoration: const BoxDecoration(
                        color: Color(0xFFE63946),
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
              ],
            ),
            IconButton(
              onPressed: _refresh,
              icon: const Icon(Icons.refresh),
              tooltip: 'Refresh',
            ),
          ],
          bottom: const TabBar(
            isScrollable: true,
            tabs: [
              Tab(text: 'All'),
              Tab(text: 'New'),
              Tab(text: 'In Progress'),
              Tab(text: 'Completed'),
              Tab(text: 'Cancelled'),
            ],
          ),
        ),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.wifi_off,
                              color: Color(0xFF6B7280), size: 30),
                          const SizedBox(height: 10),
                          Text(
                            _error!,
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: Color(0xFF6B7280)),
                          ),
                          const SizedBox(height: 12),
                          ElevatedButton(
                            onPressed: _refresh,
                            child: const Text('Retry'),
                          ),
                        ],
                      ),
                    ),
                  )
                : TabBarView(
                    children: [
                      _ordersList(_forTab('all')),
                      _ordersList(_forTab('new')),
                      _ordersList(_forTab('in_progress')),
                      _ordersList(_forTab('completed')),
                      _ordersList(_forTab('cancelled')),
                    ],
                  ),
      ),
    );
  }
}
