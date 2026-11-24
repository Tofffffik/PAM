import '../../core/network/api_client.dart';
import '../../core/network/api_exception.dart';
import '../../shared/models/route.dart' as model;
import '../repositories/route_repository.dart';
import 'json.dart';

/// Routes from `GET /routes`, with the seats taken counted by the server.
class RestRouteRepository implements RouteRepository {
  const RestRouteRepository(this._api);

  final ApiClient _api;

  /// The largest page the template allows.
  static const int _pageSize = 100;

  /// Every route, page by page. The board of a student ride share is small,
  /// and the search filters it on the device as before; the server-side
  /// filters of `GET /routes` stay available for a larger board.
  @override
  Future<List<model.Route>> fetchRoutes() async {
    final List<model.Route> routes = <model.Route>[];
    for (int page = 1; ; page++) {
      final Map<String, dynamic> body = await _api.get(
        '/routes',
        query: <String, Object>{'page': page, 'limit': _pageSize},
      );
      routes.addAll(Json.items(body).map(Json.route));
      if (routes.length >= (body['total'] as int) || Json.items(body).isEmpty) {
        return routes;
      }
    }
  }

  @override
  Future<model.Route?> findRoute(String id) async {
    try {
      return Json.route(await _api.get('/routes/$id'));
    } on ApiException catch (error) {
      if (error.statusCode == 404) return null;
      rethrow;
    }
  }

  /// The driver is whoever holds the token; [RouteDraft.driverId] is not
  /// sent — the server would not trust it anyway.
  @override
  Future<model.Route> publish(RouteDraft draft) async {
    try {
      return Json.route(
        await _api.post('/routes', <String, Object>{
          'fromCity': draft.fromCity,
          'toCity': draft.toCity,
          'departureAt': draft.departureAt.toUtc().toIso8601String(),
          'seatsTotal': draft.seatsTotal,
          'price': draft.price,
        }),
      );
    } on ApiException catch (error) {
      // The same contract as the mock: a draft outside the rules.
      if (error.code == 'VALIDATION_ERROR') {
        throw ArgumentError(error.message);
      }
      rethrow;
    }
  }
}
