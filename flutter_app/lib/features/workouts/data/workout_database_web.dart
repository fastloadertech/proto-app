import 'package:sembast_web/sembast_web.dart';

Future<Database> openWorkoutDatabase() =>
    databaseFactoryWeb.openDatabase('proto_workouts_v1');
