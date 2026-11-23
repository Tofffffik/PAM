import '../core/network/api_exception.dart';
import 'formatting.dart';

/// What the interface says when a call to the backend fails.
///
/// The server's own `message` is English and written for developers; the
/// screens map the stable `code` to their own wording instead.
abstract final class ApiMessages {
  static String describe(Object error) {
    if (error is! ApiException) {
      return 'Что-то пошло не так. Попробуйте ещё раз.';
    }
    switch (error.code) {
      case ApiException.network:
        return 'Нет соединения с сервером. Проверьте интернет и повторите.';
      case 'UNAUTHORIZED':
        return 'Сессия истекла. Войдите снова.';
      case 'EMAIL_TAKEN':
        return 'Аккаунт с этой почтой уже есть. Войдите в него.';
      case 'FORBIDDEN':
        return 'Это может сделать только водитель маршрута.';
      case 'NOT_FOUND':
        return 'Не найдено. Возможно, запись уже удалили.';
      case 'OWN_ROUTE':
        return 'Нельзя забронировать свой маршрут';
      case 'ROUTE_DEPARTED':
        return 'Этот рейс уже уехал';
      case 'NOT_ENOUGH_SEATS':
        final Object? left = error.details['seatsLeft'];
        return left is int && left > 0
            ? 'Осталось только ${Formatting.seats(left)}'
            : 'Мест на этот рейс уже нет';
      case 'ROUTE_HAS_BOOKINGS':
        return 'На маршрут есть брони — удалить его нельзя.';
      case 'VALIDATION_ERROR':
        return 'Сервер не принял данные. Проверьте поля формы.';
      default:
        return 'Ошибка сервера. Попробуйте позже.';
    }
  }

  /// Signing in: a 401 here is a wrong password, not an expired session.
  static String signIn(Object error) {
    if (error is ApiException && error.code == 'UNAUTHORIZED') {
      return 'Неверная почта или пароль';
    }
    return describe(error);
  }
}
