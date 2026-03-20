import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/auth_controller.dart';
import '../services/reception_api.dart';
import '../services/notification_service.dart';
import '../services/reception_chat.dart';
import '../widgets/gb_cached_image.dart';
import 'rooms_screen.dart';
import 'chats_screen.dart';
import 'orders_screen.dart';

class HomeShell extends StatefulWidget {
  final AuthController auth;

  const HomeShell({super.key, required this.auth});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> with WidgetsBindingObserver {
  int _index = 0;
  int _ordersTabIndex = 0; // Track which tab to show in Orders

  late final ReceptionApi _api;
  final _notificationService = NotificationService();
  final _audioPlayer = AudioPlayer();
  String? _hotelName;
  String? _hotelLogoUrl;

  StreamSubscription<Map<String, dynamic>>? _orderSubscription;
  StreamSubscription<Map<String, dynamic>>? _orderStatusUpdateSubscription;

  // In-app notification state
  bool _showInAppNotification = false;
  String _notificationTitle = '';
  String _notificationBody = '';
  Timer? _notificationTimer;

  // Periodic polling for new chats
  Timer? _chatPollingTimer;
  bool _isPollingChats = false;

  // Key to force refresh of pages
  int _refreshKey = 0;

  // Badge counts
  int _pendingOrderCount = 0;
  int _unreadChatCount = 0;

  @override
  void initState() {
    super.initState();
    _api = ReceptionApi(
      onUnauthorized: () => widget.auth.logout(),
    );
    WidgetsBinding.instance.addObserver(this);
    _loadHotel();
    _listenForNewOrders();
    _listenForOrderStatusUpdates();
    _loadPendingOrderCount();
    _updateUnreadChatCount();

    // Listen to ReceptionChat changes for unread count
    ReceptionChat.instance.addListener(_updateUnreadChatCount);

    // Start periodic polling for new chats
    _startChatPolling();

    // For service_reception, start on Orders screen
    final userRole = widget.auth.session?.role ?? '';
    if (userRole == 'service_reception') {
      _index = 2; // Orders index (will be converted to 0 for displayIndex)
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _orderSubscription?.cancel();
    _orderStatusUpdateSubscription?.cancel();
    _notificationTimer?.cancel();
    _chatPollingTimer?.cancel();
    _audioPlayer.dispose();
    ReceptionChat.instance.removeListener(_updateUnreadChatCount);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);
    if (state == AppLifecycleState.resumed) {
      debugPrint('HomeShell: App resumed, refreshing data...');
      // Increment key to force refresh of child screens
      setState(() => _refreshKey++);
      // Refresh badge counts
      _loadPendingOrderCount();
      _updateUnreadChatCount();
      // Resume chat polling
      _startChatPolling();
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive) {
      // Pause chat polling when app goes to background
      _stopChatPolling();
    }
  }

  void _listenForNewOrders() {
    _orderSubscription = _notificationService.onNewOrder.listen((data) {
      _showNewOrderNotification(data);
    });
  }

  void _listenForOrderStatusUpdates() {
    _orderStatusUpdateSubscription =
        _notificationService.onOrderStatusUpdate.listen((data) {
      debugPrint('Order status update received: $data');
      // Refresh the orders screen by incrementing the refresh key
      setState(() {
        _refreshKey++;
      });
      // Update pending order count when status changes
      _loadPendingOrderCount();
    });
  }

  Future<void> _loadPendingOrderCount() async {
    try {
      final orders = await _api.getOrders();
      final pendingCount =
          orders.where((o) => o.status.toLowerCase() == 'pending').length;
      if (mounted) {
        setState(() {
          _pendingOrderCount = pendingCount;
        });
      }
    } catch (e) {
      debugPrint('Error loading pending order count: $e');
      // Don't update state on error to avoid UI flicker
    }
  }

  void _updateUnreadChatCount() {
    if (!mounted) return;
    // Get all rooms (both active and those with messages)
    final rooms = ReceptionChat.instance.rooms;
    int totalUnread = 0;
    for (final room in rooms) {
      totalUnread += ReceptionChat.instance.unreadCount(room);
    }
    // Only update if the count actually changed to avoid unnecessary rebuilds
    if (_unreadChatCount != totalUnread) {
      setState(() {
        _unreadChatCount = totalUnread;
      });
      debugPrint(
          'Updated unread chat count: $_unreadChatCount (rooms: ${rooms.length})');
    }
  }

  void _startChatPolling() {
    _stopChatPolling(); // Stop any existing timer
    // Poll every 60 seconds for new chats
    _chatPollingTimer = Timer.periodic(const Duration(seconds: 60), (_) {
      if (mounted && !_isPollingChats) {
        _pollForNewChats();
      }
    });
    debugPrint('Started chat polling (every 60 seconds)');
  }

  void _stopChatPolling() {
    _chatPollingTimer?.cancel();
    _chatPollingTimer = null;
    debugPrint('Stopped chat polling');
  }

  Future<void> _pollForNewChats() async {
    if (_isPollingChats || !mounted) return;
    _isPollingChats = true;

    try {
      final hotelId = widget.auth.session?.hotelId;
      if (hotelId == null || hotelId <= 0) {
        _isPollingChats = false;
        return;
      }

      // Fetch all active chats
      final allChats = await _api.getAllChats();
      final rooms = await _api.getRooms();

      // Create a mapping from room_id to room number
      final roomIdToNumber = <int, String>{};
      for (final room in rooms) {
        roomIdToNumber[room.id] = room.number;
      }

      // Get currently connected rooms
      final currentlyConnectedRooms = ReceptionChat.instance.rooms.toSet();
      final newRooms = <String>{};
      bool hasNewChats = false;

      // Check for new active chats
      for (final chat in allChats) {
        final status = chat['status'] ?? chat['Status'];
        if (status == null || status.toString().toLowerCase() != 'active') {
          continue;
        }

        final isCheckedOut = chat['is_guest_checked_out'] == true;
        if (isCheckedOut) continue;

        final chatId = chat['ID'] ?? chat['id'];
        final roomId = chat['room_id'] ?? chat['RoomID'];

        if (chatId != null && roomId != null) {
          final chatIdInt =
              chatId is int ? chatId : int.tryParse(chatId.toString());
          final roomIdInt =
              roomId is int ? roomId : int.tryParse(roomId.toString());

          if (chatIdInt != null && roomIdInt != null) {
            final roomNumber =
                roomIdToNumber[roomIdInt] ?? roomIdInt.toString();

            newRooms.add(roomNumber);

            // Connect to new rooms that aren't connected yet
            if (!currentlyConnectedRooms.contains(roomNumber)) {
              hasNewChats = true;
              debugPrint(
                  'Polling: Found new chat for room $roomNumber, connecting...');
              await ReceptionChat.instance.connectToRoom(
                roomNumber,
                chatId: chatIdInt,
                roomId: roomIdInt,
              );
            }
          }
        }
      }

      // Disconnect from rooms that no longer have active chats
      for (final room in currentlyConnectedRooms) {
        if (!newRooms.contains(room)) {
          debugPrint(
              'Polling: Room $room no longer has active chat, disconnecting...');
          ReceptionChat.instance.disconnectFromRoom(room);
        }
      }

      // Update unread count after polling
      if (mounted) {
        _updateUnreadChatCount();
      }

      if (hasNewChats) {
        debugPrint('Polling: Detected new chats, badge updated');
      }
    } catch (e) {
      debugPrint('Error polling for new chats: $e');
      // Don't show error to user, just log it
    } finally {
      _isPollingChats = false;
    }
  }

  Future<void> _playNotificationSound() async {
    try {
      await _audioPlayer.play(AssetSource('notification_sound.mp3'));
    } catch (e) {
      debugPrint('Error playing notification sound: $e');
    }
  }

  void _showNewOrderNotification(Map<String, dynamic> data) {
    final orderId = data['order_id']?.toString() ?? '';
    final roomId = data['room_id']?.toString() ?? '';

    setState(() {
      _showInAppNotification = true;
      _notificationTitle =
          orderId.isNotEmpty ? 'New Order #$orderId' : 'New Order';
      _notificationBody =
          roomId.isNotEmpty ? 'From Room $roomId' : 'New order received';
    });

    // Update pending order count when new order arrives
    _loadPendingOrderCount();

    // Play notification sound
    _playNotificationSound();

    // Auto-hide after 8 seconds
    _notificationTimer?.cancel();
    _notificationTimer = Timer(const Duration(seconds: 8), () {
      if (mounted) {
        setState(() => _showInAppNotification = false);
      }
    });
  }

  void _onNotificationTap() {
    _notificationTimer?.cancel();
    setState(() {
      _showInAppNotification = false;
      _ordersTabIndex = 1; // New tab index
      _index = 2; // Orders page index
      _refreshKey++; // Force refresh of OrdersScreen to show the new order
    });
  }

  void _dismissNotification() {
    _notificationTimer?.cancel();
    setState(() => _showInAppNotification = false);
  }

  Widget _buildIconWithBadge(Icon icon, int count) {
    if (count <= 0) {
      return icon;
    }
    return Stack(
      clipBehavior: Clip.none,
      children: [
        icon,
        Positioned(
          right: -6,
          top: -6,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: const Color(0xFFE63946),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: Colors.white, width: 2),
            ),
            constraints: const BoxConstraints(
              minWidth: 18,
              minHeight: 18,
            ),
            child: Text(
              count > 99 ? '99+' : count.toString(),
              style: const TextStyle(
                color: Colors.white,
                fontSize: 11,
                fontWeight: FontWeight.w900,
              ),
              textAlign: TextAlign.center,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildSelectedIconWithBadge(Icon selectedIcon, int count) {
    if (count <= 0) {
      return selectedIcon;
    }
    return Stack(
      clipBehavior: Clip.none,
      children: [
        selectedIcon,
        Positioned(
          right: -6,
          top: -6,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: const Color(0xFFE63946),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: Colors.white, width: 2),
            ),
            constraints: const BoxConstraints(
              minWidth: 18,
              minHeight: 18,
            ),
            child: Text(
              count > 99 ? '99+' : count.toString(),
              style: const TextStyle(
                color: Colors.white,
                fontSize: 11,
                fontWeight: FontWeight.w900,
              ),
              textAlign: TextAlign.center,
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _loadHotel() async {
    final id = widget.auth.session?.hotelId;
    if (id == null || id <= 0) return;

    try {
      final hotel = await _api.getHotel(id);
      if (!mounted) return;
      setState(() {
        _hotelName = hotel.name.trim().isEmpty ? null : hotel.name.trim();
        _hotelLogoUrl = hotel.imageUrl.trim().isEmpty ? null : hotel.imageUrl;
      });
    } catch (_) {
      // Don't block UI if hotel info can't be loaded
    }
  }

  Future<void> _launchMiitelCall() async {
    // Launch Miitel deeplink directly without extension
    final uri = Uri.parse('miitel://');
    debugPrint('Attempting to launch Miitel deeplink: ${uri.toString()}');

    try {
      // Use externalApplication mode to ensure it opens in the Miitel app
      final launched = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );

      debugPrint('Miitel launch result: $launched');
    } on PlatformException catch (e) {
      // Handle platform-specific exceptions (e.g., app not found)
      debugPrint('Miitel launch PlatformException: ${e.message}');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content:
                Text('Miitel app not found. Error: ${e.message ?? e.code}'),
            backgroundColor: const Color(0xFFE63946),
            duration: const Duration(seconds: 3),
          ),
        );
      }
    } catch (e) {
      // Handle any other exceptions during launch
      debugPrint('Miitel launch error: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Unable to open Miitel. Error: $e'),
            backgroundColor: const Color(0xFFE63946),
            duration: const Duration(seconds: 3),
          ),
        );
      }
    }
  }

  Widget _buildHotelInfo(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final hotelId = widget.auth.session?.hotelId;
    final hotelName =
        _hotelName ?? (hotelId != null ? 'Hotel #$hotelId' : 'Hotel');
    final userRole = widget.auth.session?.role ?? '';

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: scheme.surface,
        border: Border(
          bottom: BorderSide(color: scheme.outlineVariant.withOpacity(0.3)),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  width: 56,
                  height: 56,
                  color: scheme.primary.withOpacity(0.10),
                  child: _hotelLogoUrl == null
                      ? Icon(Icons.hotel, color: scheme.primary, size: 28)
                      : GbCachedImage(
                          url: _hotelLogoUrl!,
                          fit: BoxFit.cover,
                          error: Icon(Icons.hotel,
                              color: scheme.primary, size: 28),
                        ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      hotelName,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontWeight: FontWeight.w900,
                        color: scheme.onSurface,
                        fontSize: 16,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      userRole == 'service_reception'
                          ? 'Service Reception'
                          : 'Reception',
                      style: TextStyle(
                        color: scheme.onSurfaceVariant,
                        fontWeight: FontWeight.w600,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildInAppNotification(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return AnimatedPositioned(
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOutCubic,
      top: _showInAppNotification ? 16 : -120,
      left: 0,
      right: 0,
      child: Center(
        child: Material(
          color: Colors.transparent,
          child: Container(
            constraints: const BoxConstraints(maxWidth: 420),
            margin: const EdgeInsets.symmetric(horizontal: 16),
            decoration: BoxDecoration(
              color: scheme.primaryContainer,
              borderRadius: BorderRadius.circular(16),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.15),
                  blurRadius: 20,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: InkWell(
              onTap: _onNotificationTap,
              borderRadius: BorderRadius.circular(16),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFB347).withOpacity(0.2),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(
                        Icons.receipt_long,
                        color: Color(0xFFFFB347),
                        size: 24,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            _notificationTitle,
                            style: TextStyle(
                              fontWeight: FontWeight.w900,
                              fontSize: 15,
                              color: scheme.onPrimaryContainer,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            _notificationBody,
                            style: TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 13,
                              color: scheme.onPrimaryContainer.withOpacity(0.7),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Tap to view order',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 12,
                              color: scheme.primary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed: _dismissNotification,
                      icon: Icon(
                        Icons.close,
                        color: scheme.onPrimaryContainer.withOpacity(0.5),
                        size: 20,
                      ),
                      visualDensity: VisualDensity.compact,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final userRole = widget.auth.session?.role ?? '';
    final isServiceReception = userRole == 'service_reception';

    // For service_reception, only show Orders screen
    final pages = isServiceReception
        ? [
            OrdersScreen(
                key: ValueKey('orders_${_ordersTabIndex}_$_refreshKey'),
                initialTabIndex: _ordersTabIndex),
          ]
        : [
            RoomsScreen(key: ValueKey('rooms_$_refreshKey'), auth: widget.auth),
            ChatsScreen(key: ValueKey('chats_$_refreshKey')),
            OrdersScreen(
                key: ValueKey('orders_${_ordersTabIndex}_$_refreshKey'),
                initialTabIndex: _ordersTabIndex),
          ];

    // For service_reception, always show Orders (index 0)
    final displayIndex = isServiceReception ? 0 : _index;

    final width = MediaQuery.sizeOf(context).width;
    final extendedRail = width >= 900;

    return Scaffold(
      body: SafeArea(
        child: Stack(
          children: [
            LayoutBuilder(
              builder: (context, constraints) {
                return Row(
                  children: [
                    // Left Sidebar: Hotel Info + Navigation + User Actions
                    SizedBox(
                      width: extendedRail ? 280.0 : 88.0,
                      height: constraints.maxHeight,
                      child: Container(
                        margin: const EdgeInsets.fromLTRB(10, 10, 8, 10),
                        decoration: BoxDecoration(
                          color: Theme.of(context).colorScheme.surface,
                          borderRadius: BorderRadius.circular(22),
                          border: Border.all(
                            color: Theme.of(context)
                                .colorScheme
                                .outlineVariant
                                .withOpacity(0.35),
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: const Color(0xFF0E3A6A).withOpacity(0.08),
                              blurRadius: 18,
                              offset: const Offset(0, 6),
                            ),
                          ],
                        ),
                        child: Column(
                          children: [
                            // Hotel Information
                            if (extendedRail) _buildHotelInfo(context),
                            // Navigation - only show for non-service_reception, or use simple layout for service_reception
                            if (isServiceReception)
                              // For service_reception, show a simple info section instead of NavigationRail
                              Expanded(
                                child: Column(
                                  children: [
                                    Expanded(
                                      child: Center(
                                        child: Column(
                                          mainAxisAlignment:
                                              MainAxisAlignment.center,
                                          children: [
                                            Icon(
                                              Icons.receipt_long,
                                              size: 48,
                                              color: Theme.of(context)
                                                  .colorScheme
                                                  .primary
                                                  .withOpacity(0.6),
                                            ),
                                            const SizedBox(height: 12),
                                            Text(
                                              'Orders',
                                              style: TextStyle(
                                                fontSize: 18,
                                                fontWeight: FontWeight.w700,
                                                color: Theme.of(context)
                                                    .colorScheme
                                                    .onSurface,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                    // Call button positioned at bottom with spacing
                                    Padding(
                                      padding: const EdgeInsets.fromLTRB(
                                          12, 16, 12, 8),
                                      child: extendedRail
                                          ? SizedBox(
                                              width: double.infinity,
                                              child: OutlinedButton.icon(
                                                onPressed: _launchMiitelCall,
                                                style: OutlinedButton.styleFrom(
                                                  padding: const EdgeInsets
                                                      .symmetric(vertical: 10),
                                                ),
                                                icon: const Icon(Icons.phone,
                                                    size: 18),
                                                label: const Text('Call'),
                                              ),
                                            )
                                          : IconButton(
                                              onPressed: _launchMiitelCall,
                                              icon: const Icon(Icons.phone),
                                              tooltip: 'Call',
                                            ),
                                    ),
                                  ],
                                ),
                              )
                            else
                              Expanded(
                                child: Column(
                                  children: [
                                    Expanded(
                                      child: NavigationRail(
                                        extended: extendedRail,
                                        selectedIndex: displayIndex,
                                        onDestinationSelected: (i) {
                                          setState(() {
                                            _index = i;
                                            // Reset orders tab to "All" when manually navigating
                                            if (i == 2) {
                                              _ordersTabIndex = 0;
                                              // Refresh pending order count when navigating to Orders
                                              _loadPendingOrderCount();
                                            }
                                          });
                                          // Update unread chat count when navigating (chats already update via listener)
                                          if (i == 1) {
                                            _updateUnreadChatCount();
                                          }
                                        },
                                        leading: extendedRail
                                            ? null
                                            : Padding(
                                                padding:
                                                    const EdgeInsets.fromLTRB(
                                                        12, 12, 12, 8),
                                                child: Container(
                                                  width: 36,
                                                  height: 36,
                                                  decoration: BoxDecoration(
                                                    color: Theme.of(context)
                                                        .colorScheme
                                                        .primary
                                                        .withOpacity(0.12),
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            12),
                                                  ),
                                                  child: Icon(
                                                    Icons.desk_outlined,
                                                    color: Theme.of(context)
                                                        .colorScheme
                                                        .primary,
                                                  ),
                                                ),
                                              ),
                                        destinations: [
                                          const NavigationRailDestination(
                                            icon: Icon(
                                                Icons.meeting_room_outlined),
                                            selectedIcon:
                                                Icon(Icons.meeting_room),
                                            label: Text('Rooms'),
                                          ),
                                          NavigationRailDestination(
                                            icon: _buildIconWithBadge(
                                              const Icon(
                                                  Icons.chat_bubble_outline),
                                              _unreadChatCount,
                                            ),
                                            selectedIcon:
                                                _buildSelectedIconWithBadge(
                                              const Icon(Icons.chat_bubble),
                                              _unreadChatCount,
                                            ),
                                            label: const Text('Chats'),
                                          ),
                                          NavigationRailDestination(
                                            icon: _buildIconWithBadge(
                                              const Icon(
                                                  Icons.receipt_long_outlined),
                                              _pendingOrderCount,
                                            ),
                                            selectedIcon:
                                                _buildSelectedIconWithBadge(
                                              const Icon(Icons.receipt_long),
                                              _pendingOrderCount,
                                            ),
                                            label: const Text('Orders'),
                                          ),
                                        ],
                                      ),
                                    ),
                                    // Call button positioned at bottom with spacing
                                    Padding(
                                      padding: const EdgeInsets.fromLTRB(
                                          12, 16, 12, 8),
                                      child: extendedRail
                                          ? SizedBox(
                                              width: double.infinity,
                                              child: OutlinedButton.icon(
                                                onPressed: _launchMiitelCall,
                                                style: OutlinedButton.styleFrom(
                                                  padding: const EdgeInsets
                                                      .symmetric(vertical: 10),
                                                ),
                                                icon: const Icon(Icons.phone,
                                                    size: 18),
                                                label: const Text('Call'),
                                              ),
                                            )
                                          : IconButton(
                                              onPressed: _launchMiitelCall,
                                              icon: const Icon(Icons.phone),
                                              tooltip: 'Call',
                                            ),
                                    ),
                                  ],
                                ),
                              ),
                            // User Info & Actions (Call & Logout)
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                border: Border(
                                  top: BorderSide(
                                      color: Theme.of(context)
                                          .colorScheme
                                          .outlineVariant
                                          .withOpacity(0.3)),
                                ),
                              ),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (extendedRail &&
                                      widget.auth.session?.name != null)
                                    Padding(
                                      padding: const EdgeInsets.only(bottom: 8),
                                      child: Row(
                                        children: [
                                          Icon(
                                            Icons.person_outline,
                                            size: 16,
                                            color: Theme.of(context)
                                                .colorScheme
                                                .onSurfaceVariant,
                                          ),
                                          const SizedBox(width: 8),
                                          Expanded(
                                            child: Text(
                                              widget.auth.session!.name!,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontWeight: FontWeight.w600,
                                                fontSize: 13,
                                                color: Theme.of(context)
                                                    .colorScheme
                                                    .onSurfaceVariant,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  SizedBox(
                                    width: double.infinity,
                                    child: extendedRail
                                        ? OutlinedButton.icon(
                                            onPressed: () =>
                                                widget.auth.logout(),
                                            style: OutlinedButton.styleFrom(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                      vertical: 10),
                                            ),
                                            icon: const Icon(Icons.logout,
                                                size: 18),
                                            label: const Text('Logout'),
                                          )
                                        : IconButton(
                                            onPressed: () =>
                                                widget.auth.logout(),
                                            icon: const Icon(Icons.logout),
                                            tooltip: 'Logout',
                                          ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    // Right Side: Content Only
                    Expanded(
                      child: Container(
                        margin: const EdgeInsets.fromLTRB(0, 10, 10, 10),
                        decoration: BoxDecoration(
                          color: Theme.of(context).colorScheme.surface,
                          borderRadius: BorderRadius.circular(22),
                          border: Border.all(
                            color: Theme.of(context)
                                .colorScheme
                                .outlineVariant
                                .withOpacity(0.30),
                          ),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child:
                            IndexedStack(index: displayIndex, children: pages),
                      ),
                    ),
                  ],
                );
              },
            ),
            // In-app notification overlay
            _buildInAppNotification(context),
          ],
        ),
      ),
    );
  }
}
