import 'activity_sources.dart';
import 'health_source_native.dart'
    if (dart.library.js_interop) 'health_source_web.dart' as platform;

HealthStepSource createHealthStepSource() => platform.createHealthStepSource();
