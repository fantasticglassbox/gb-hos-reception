import 'package:flutter/material.dart';

import '../models/room.dart';
import '../models/room_checkin.dart';
import '../services/reception_api.dart';
import '../services/auth_controller.dart';

class RoomsScreen extends StatefulWidget {
  final AuthController auth;

  const RoomsScreen({super.key, required this.auth});

  @override
  State<RoomsScreen> createState() => _RoomsScreenState();
}

class _RoomsScreenState extends State<RoomsScreen> {
  late final ReceptionApi _api;

  bool _loading = true;
  String? _error;
  List<Room> _rooms = const [];
  List<RoomCheckIn> _checkIns = const [];

  int? _selectedFloor;
  String? _selectedStatus; // null = all, 'available', 'occupied', 'maintenance'

  @override
  void initState() {
    super.initState();
    _api = ReceptionApi(
      onUnauthorized: () => widget.auth.logout(),
    );
    _refresh();
  }

  Future<void> _refresh() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final hotelId = widget.auth.session?.hotelId;
      if (hotelId == null || hotelId <= 0) {
        setState(() {
          _error = 'No hotel assigned to this account';
          _loading = false;
        });
        return;
      }

      // Fetch rooms and check-ins in parallel
      final results = await Future.wait([
        _api.getRooms(hotelId: hotelId),
        _api.getRoomCheckIns(hotelId: hotelId, status: 'checked_in'),
      ]);

      if (!mounted) return;
      setState(() {
        _rooms = results[0] as List<Room>;
        _checkIns = results[1] as List<RoomCheckIn>;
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

  List<Room> get _filteredRooms {
    return _rooms.where((room) {
      if (_selectedFloor != null && room.floorNo != _selectedFloor)
        return false;
      if (_selectedStatus != null && room.status != _selectedStatus)
        return false;
      return true;
    }).toList()
      ..sort((a, b) {
        // Sort by floor, then by room number
        if (a.floorNo != b.floorNo) return a.floorNo.compareTo(b.floorNo);
        return a.number.compareTo(b.number);
      });
  }

  List<int> get _availableFloors {
    final floors = _rooms.map((r) => r.floorNo).toSet().toList()..sort();
    return floors;
  }

  RoomCheckIn? _getActiveCheckIn(int roomId) {
    try {
      return _checkIns.firstWhere((ci) => ci.roomId == roomId);
    } catch (_) {
      return null;
    }
  }

  Color _statusColor(String status) {
    switch (status.toLowerCase()) {
      case 'available':
        return const Color(0xFF06A77D); // Green
      case 'occupied':
        return const Color(0xFFE63946); // Red
      case 'maintenance':
        return const Color(0xFFFFB347); // Orange
      default:
        return const Color(0xFF6B7280); // Gray
    }
  }

  IconData _statusIcon(String status) {
    switch (status.toLowerCase()) {
      case 'available':
        return Icons.check_circle_outline;
      case 'occupied':
        return Icons.hotel;
      case 'maintenance':
        return Icons.build;
      default:
        return Icons.help_outline;
    }
  }

  Future<void> _handleCheckIn(Room room) async {
    final hotelId = widget.auth.session?.hotelId;
    if (hotelId == null || hotelId <= 0) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No hotel assigned to this account'),
          backgroundColor: Color(0xFFE63946),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    // Use default guest name: "Guest {hotel_id}"
    final guestName = 'Guest $hotelId';

    try {
      await _api.checkInRoom(
        room.id,
        guestName: guestName,
      );
      if (!mounted) return;
      await _refresh();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Room ${room.number} checked in successfully'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to check in: $e'),
          backgroundColor: const Color(0xFFE63946),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _handleCheckout(Room room) async {
    final checkIn = _getActiveCheckIn(room.id);
    if (checkIn == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No active check-in found for this room'),
          backgroundColor: Color(0xFFE63946),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Check Out Room'),
        content: Text('Check out Room ${room.number}?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Check Out'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    try {
      await _api.checkoutRoom(checkIn.id);
      if (!mounted) return;
      await _refresh();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Room ${room.number} checked out successfully'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to checkout: $e'),
          backgroundColor: const Color(0xFFE63946),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }


  @override
  Widget build(BuildContext context) {
    final filteredRooms = _filteredRooms;
    final floors = _availableFloors;

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Rooms',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        actions: [
          IconButton(
            onPressed: _refresh,
            icon: const Icon(Icons.refresh),
            tooltip: 'Refresh',
          ),
        ],
      ),
      body: Column(
        children: [
          // Filters
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Row(
              children: [
                // Floor Filter
                Expanded(
                  child: DropdownButtonFormField<int>(
                    value: _selectedFloor,
                    decoration: const InputDecoration(
                      labelText: 'Floor',
                      isDense: true,
                      border: OutlineInputBorder(),
                      contentPadding:
                          EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    ),
                    items: [
                      const DropdownMenuItem<int>(
                        value: null,
                        child: Text('All Floors'),
                      ),
                      ...floors.map((floor) => DropdownMenuItem<int>(
                            value: floor,
                            child: Text('Floor $floor'),
                          )),
                    ],
                    onChanged: (value) {
                      setState(() {
                        _selectedFloor = value;
                      });
                    },
                  ),
                ),
                const SizedBox(width: 12),
                // Status Filter
                Expanded(
                  child: DropdownButtonFormField<String>(
                    value: _selectedStatus,
                    decoration: const InputDecoration(
                      labelText: 'Availability',
                      isDense: true,
                      border: OutlineInputBorder(),
                      contentPadding:
                          EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    ),
                    items: const [
                      DropdownMenuItem<String>(
                        value: null,
                        child: Text('All'),
                      ),
                      DropdownMenuItem<String>(
                        value: 'available',
                        child: Text('Available'),
                      ),
                      DropdownMenuItem<String>(
                        value: 'occupied',
                        child: Text('Occupied'),
                      ),
                      DropdownMenuItem<String>(
                        value: 'maintenance',
                        child: Text('Maintenance'),
                      ),
                    ],
                    onChanged: (value) {
                      setState(() {
                        _selectedStatus = value;
                      });
                    },
                  ),
                ),
              ],
            ),
          ),
          // Room count
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(
              children: [
                Text(
                  '${filteredRooms.length} room${filteredRooms.length != 1 ? 's' : ''}',
                  style: const TextStyle(
                    color: Color(0xFF6B7280),
                    fontWeight: FontWeight.w600,
                    fontSize: 14,
                  ),
                ),
                const Spacer(),
                // Legend
                Row(
                  children: [
                    _buildLegendItem('Available', const Color(0xFF06A77D)),
                    const SizedBox(width: 16),
                    _buildLegendItem('Occupied', const Color(0xFFE63946)),
                    const SizedBox(width: 16),
                    _buildLegendItem('Maintenance', const Color(0xFFFFB347)),
                  ],
                ),
              ],
            ),
          ),
          // Rooms Grid (Theatre Style)
          Expanded(
            child: _loading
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
                                style: const TextStyle(
                                  color: Color(0xFF6B7280),
                                ),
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
                    : RefreshIndicator(
                        onRefresh: _refresh,
                        child: filteredRooms.isEmpty
                            ? Center(
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.hotel_outlined,
                                      size: 64,
                                      color: Colors.grey[400],
                                    ),
                                    const SizedBox(height: 16),
                                    Text(
                                      'No rooms found',
                                      style: TextStyle(
                                        color: Colors.grey[600],
                                        fontSize: 16,
                                      ),
                                    ),
                                  ],
                                ),
                              )
                            : GridView.builder(
                                padding: const EdgeInsets.all(16),
                                gridDelegate:
                                    const SliverGridDelegateWithFixedCrossAxisCount(
                                  crossAxisCount: 4,
                                  childAspectRatio: 0.85,
                                  crossAxisSpacing: 12,
                                  mainAxisSpacing: 12,
                                ),
                                itemCount: filteredRooms.length,
                                itemBuilder: (context, index) {
                                  final room = filteredRooms[index];
                                  final isOccupied = room.status == 'occupied';
                                  final statusColor = _statusColor(room.status);

                                  return Card(
                                    elevation: 2,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(12),
                                      side: BorderSide(
                                        color: statusColor.withOpacity(0.3),
                                        width: 2,
                                      ),
                                    ),
                                    child: InkWell(
                                      onTap: () {
                                        // Could show room details
                                      },
                                      borderRadius: BorderRadius.circular(12),
                                      child: Padding(
                                        padding: const EdgeInsets.all(12),
                                        child: Column(
                                          mainAxisAlignment:
                                              MainAxisAlignment.spaceBetween,
                                          children: [
                                            // Room Number and Status
                                            Column(
                                              children: [
                                                Row(
                                                  mainAxisAlignment:
                                                      MainAxisAlignment
                                                          .spaceBetween,
                                                  children: [
                                                    Expanded(
                                                      child: Text(
                                                        room.number,
                                                        style: const TextStyle(
                                                          fontWeight:
                                                              FontWeight.w900,
                                                          fontSize: 18,
                                                          color:
                                                              Color(0xFF1A1A2E),
                                                        ),
                                                        overflow: TextOverflow
                                                            .ellipsis,
                                                      ),
                                                    ),
                                                    Icon(
                                                      _statusIcon(room.status),
                                                      color: statusColor,
                                                      size: 20,
                                                    ),
                                                  ],
                                                ),
                                                const SizedBox(height: 4),
                                                Text(
                                                  'Floor ${room.floorNo}',
                                                  style: TextStyle(
                                                    fontSize: 11,
                                                    color: Colors.grey[600],
                                                    fontWeight: FontWeight.w600,
                                                  ),
                                                ),
                                                if (room.type.isNotEmpty) ...[
                                                  const SizedBox(height: 2),
                                                  Text(
                                                    room.type,
                                                    style: TextStyle(
                                                      fontSize: 10,
                                                      color: Colors.grey[500],
                                                    ),
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                  ),
                                                ],
                                              ],
                                            ),
                                            // Status Badge
                                            Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                      horizontal: 8,
                                                      vertical: 4),
                                              decoration: BoxDecoration(
                                                color: statusColor
                                                    .withOpacity(0.12),
                                                borderRadius:
                                                    BorderRadius.circular(6),
                                              ),
                                              child: Text(
                                                room.status.toUpperCase(),
                                                style: TextStyle(
                                                  color: statusColor,
                                                  fontWeight: FontWeight.w800,
                                                  fontSize: 10,
                                                ),
                                              ),
                                            ),
                                            // Action Buttons
                                            SizedBox(
                                              width: double.infinity,
                                              child: isOccupied
                                                  ? OutlinedButton.icon(
                                                      onPressed: () =>
                                                          _handleCheckout(room),
                                                      icon: const Icon(
                                                          Icons.logout,
                                                          size: 16),
                                                      label: const Text(
                                                        'Check Out',
                                                        style: TextStyle(
                                                            fontSize: 12),
                                                      ),
                                                      style: OutlinedButton
                                                          .styleFrom(
                                                        foregroundColor:
                                                            const Color(
                                                                0xFFE63946),
                                                        side: const BorderSide(
                                                            color: Color(
                                                                0xFFE63946)),
                                                        padding:
                                                            const EdgeInsets
                                                                .symmetric(
                                                                vertical: 8),
                                                      ),
                                                    )
                                                  : FilledButton.icon(
                                                      onPressed: room.status ==
                                                              'maintenance'
                                                          ? null
                                                          : () =>
                                                              _handleCheckIn(
                                                                  room),
                                                      icon: const Icon(
                                                          Icons.login,
                                                          size: 16),
                                                      label: const Text(
                                                        'Check In',
                                                        style: TextStyle(
                                                            fontSize: 12),
                                                      ),
                                                      style: FilledButton
                                                          .styleFrom(
                                                        backgroundColor:
                                                            statusColor,
                                                        padding:
                                                            const EdgeInsets
                                                                .symmetric(
                                                                vertical: 8),
                                                      ),
                                                    ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  );
                                },
                              ),
                      ),
          ),
        ],
      ),
    );
  }

  Widget _buildLegendItem(String label, Color color) {
    return Row(
      children: [
        Container(
          width: 12,
          height: 12,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 4),
        Text(
          label,
          style: const TextStyle(
            fontSize: 12,
            color: Color(0xFF6B7280),
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }

}
