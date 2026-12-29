abstract final class AppRoutes {
  static const login = '/login';
  static const register = '/register';
  static const dashboard = '/dashboard';
  static const newTrip = '$dashboard/trips/new';
  static String editTrip(int id) => '$dashboard/trips/$id/edit';
}
