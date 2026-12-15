import 'package:sembast_web/sembast_web.dart';

Future<Database> openNutritionDatabase() =>
    databaseFactoryWeb.openDatabase('proto_nutrition_v1');
