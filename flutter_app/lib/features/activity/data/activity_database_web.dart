import 'package:sembast_web/sembast_web.dart';

Future<Database> openActivityDatabase() =>
    databaseFactoryWeb.openDatabase('proto_activity_v1');
