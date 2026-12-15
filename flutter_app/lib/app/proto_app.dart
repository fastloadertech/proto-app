import 'dart:async';

import 'package:flutter/material.dart';

import '../core/api/api_client.dart';
import '../core/api/api_config.dart';
import '../core/api/http_api_transport.dart';
import '../core/state/app_controller.dart';
import '../core/theme/proto_theme.dart';
import '../features/auth/data/api_auth_repository.dart';
import '../features/auth/data/local_auth_repository.dart';
import '../features/auth/domain/auth_repository.dart';
import '../features/auth/presentation/login_screen.dart';
import '../features/auth/presentation/splash_screen.dart';
import '../features/activity/data/activity_controller.dart';
import '../features/activity/data/activity_store.dart';
import '../features/activity/data/geolocator_source.dart';
import '../features/activity/data/health_source.dart';
import '../features/activity/presentation/activity_screen.dart';
import '../features/nutrition/data/food_provider.dart';
import '../features/nutrition/data/nutrition_controller.dart';
import '../features/nutrition/data/nutrition_store.dart';
import '../features/nutrition/presentation/nutrition_screen.dart';
import '../features/workouts/data/workout_controller.dart';
import '../features/workouts/data/workout_store.dart';
import '../features/workouts/presentation/workout_screen.dart';
import '../features/health/presentation/health_dashboard_screen.dart';
import '../features/bag/presentation/bag_screen.dart';
import '../features/catalog/data/api_catalog_repository.dart';
import '../features/catalog/data/local_catalog_repository.dart';
import '../features/catalog/domain/catalog_repository.dart';
import '../features/checkout/presentation/checkout_screen.dart';
import '../features/checkout/presentation/delivery_address_screen.dart';
import '../features/orders/presentation/orders_screen.dart';
import '../features/orders/data/api_order_repository.dart';
import '../features/orders/domain/order_repository.dart';
import 'main_shell.dart';

class ProtoApp extends StatefulWidget {
  const ProtoApp({
    super.key,
    this.liveAuth = ApiConfig.liveCustomerAuth,
    this.liveCatalog = ApiConfig.liveCatalog,
    this.liveOrders = ApiConfig.liveOrders,
    this.liveDeliveryStatus = ApiConfig.liveDeliveryStatus,
    this.authRepository,
    this.catalogRepository,
    this.orderRepository,
    this.apiTransport,
    this.activityController,
    this.nutritionController,
    this.workoutController,
  });
  final bool liveAuth;
  final bool liveCatalog;
  final bool liveOrders;
  final bool liveDeliveryStatus;
  final AuthRepository? authRepository;
  final CatalogRepository? catalogRepository;
  final OrderRepository? orderRepository;
  final ApiTransport? apiTransport;
  final ActivityController? activityController;
  final NutritionController? nutritionController;
  final WorkoutController? workoutController;
  @override
  State<ProtoApp> createState() => _ProtoAppState();
}

class _ProtoAppState extends State<ProtoApp> {
  late final ActivityController _activityController =
      widget.activityController ??
      ActivityController(
        openStore: openActivityStore,
        health: createHealthStepSource(),
        gps: GeolocatorSource(),
      );
  late final NutritionController _nutritionController =
      widget.nutritionController ??
      NutritionController(
        openStore: openNutritionStore,
        provider: OpenFoodFactsProvider(),
      );
  late final WorkoutController _workoutController =
      widget.workoutController ??
      WorkoutController(openStore: openWorkoutStore);
  late final ApiTransport? _transport =
      widget.apiTransport ??
      ((widget.liveAuth && widget.authRepository == null) ||
              (widget.liveCatalog && widget.catalogRepository == null) ||
              (widget.liveOrders && widget.orderRepository == null)
          ? HttpApiTransport()
          : null);
  late final ApiClient? _client = _transport == null
      ? null
      : ApiClient(transport: _transport);
  late final AuthRepository _authRepository =
      widget.authRepository ??
      (widget.liveAuth ? ApiAuthRepository(_client!) : LocalAuthRepository());
  late final CatalogRepository _catalogRepository =
      widget.catalogRepository ??
      (widget.liveCatalog
          ? ApiCatalogRepository(_client!)
          : const LocalCatalogSource());
  late final OrderRepository? _orderRepository =
      widget.orderRepository ??
      (widget.liveOrders
          ? ApiOrderRepository(
              client: _client!,
              auth: _authRepository,
              catalog: _catalogRepository,
              loadDeliveryStatus: widget.liveDeliveryStatus,
            )
          : null);
  late final _controller = AppController(
    authRepository: _authRepository,
    catalogRepository: _catalogRepository,
    orderRepository: _orderRepository,
  );
  @override
  void initState() {
    super.initState();
    if (widget.liveCatalog) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_controller.refreshCatalog());
      });
    }
  }

  @override
  void dispose() {
    if (widget.activityController == null) _activityController.dispose();
    if (widget.nutritionController == null) _nutritionController.dispose();
    if (widget.workoutController == null) _workoutController.dispose();
    _controller.dispose();
    if (widget.apiTransport == null && _transport is HttpApiTransport) {
      _transport.close();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AppScope(
    controller: _controller,
    child: MaterialApp(
      title: 'Proto — Fuel your next level',
      debugShowCheckedModeBanner: false,
      theme: ProtoTheme.theme,
      initialRoute: '/splash',
      routes: {
        '/splash': (context) => SplashScreen(
          onComplete: () async {
            CustomerSession? session;
            try {
              session = await _controller.restoreSession();
            } catch (_) {
              // A failed restore returns to sign-in; the repository owns token state.
            }
            if (!context.mounted) return;
            Navigator.of(
              context,
            ).pushReplacementNamed(session == null ? '/login' : '/shop');
          },
        ),
        '/login': (context) => LoginScreen(
          liveAuth: widget.liveAuth,
          onDemoSignIn: AppScope.of(context).signInDemo,
          onApiSignIn: (phone, code) =>
              AppScope.of(context).signIn(phone, code: code),
          onContinue: () => Navigator.of(
            context,
          ).pushNamedAndRemoveUntil('/shop', (_) => false),
        ),
        '/shop': (context) => MainShell(liveAuth: widget.liveAuth),
        '/bag': (context) => BagScreen(
          standalone: true,
          onBrowse: () => Navigator.of(context).popUntil(
            (route) => route.settings.name == '/shop' || route.isFirst,
          ),
        ),
        '/checkout': (context) => const CheckoutScreen(),
        '/addresses': (context) => const DeliveryAddressScreen(),
        '/orders': (context) => const OrdersScreen(),
        '/activity': (context) =>
            ActivityScreen(controller: _activityController),
        '/nutrition': (context) =>
            NutritionScreen(controller: _nutritionController),
        '/workouts': (context) => WorkoutScreen(
          controller: _workoutController,
          activity: _activityController,
          nutrition: _nutritionController,
        ),
        '/health': (context) => HealthDashboardScreen(
          activity: _activityController,
          nutrition: _nutritionController,
          workouts: _workoutController,
        ),
      },
    ),
  );
}
