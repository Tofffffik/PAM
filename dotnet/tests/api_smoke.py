"""End-to-end check of the CarPool API on a running server.

    python tests/api_smoke.py [base_url]      (default http://localhost:8080)

Registers three throw-away users and walks the whole contract: routes CRUD
with filters and pagination, booking with its refusals (409 codes), the
transaction that keeps the last seat for one passenger, cancelling, public
profiles. Only the standard library; exits with 1 when a check fails.
"""
import datetime, json, sys, urllib.parse, urllib.request, urllib.error, uuid

BASE = next((a for a in sys.argv[1:] if a.startswith('http')), 'http://localhost:8080')
fails = 0


def call(method, path, body=None, token=None):
    data = json.dumps(body).encode('utf-8') if body is not None else None
    req = urllib.request.Request(BASE + urllib.parse.quote(path, safe='/?&=:+'), data=data, method=method)
    if data is not None:
        req.add_header('Content-Type', 'application/json; charset=utf-8')
    if token:
        req.add_header('Authorization', 'Bearer ' + token)
    try:
        with urllib.request.urlopen(req) as r:
            raw = r.read()
            return r.status, (json.loads(raw) if raw else None)
    except urllib.error.HTTPError as e:
        raw = e.read()
        return e.code, (json.loads(raw) if raw else None)


def check(name, cond, info=''):
    global fails
    print(('ok   ' if cond else 'FAIL ') + name + ('' if cond else f'  -> {info}'))
    if not cond:
        fails += 1


def user(name):
    email = f'{uuid.uuid4().hex[:8]}@student.utm.md'
    s, b = call('POST', '/auth/register', {'email': email, 'password': 'Demo1234', 'name': name})
    check(f'register {name}', s == 201, (s, b))
    return b['token'], b['user']


dep = (datetime.datetime.now(datetime.timezone.utc) + datetime.timedelta(days=1)).isoformat()
driver, drv = user('Водитель Тест')
passenger, _ = user('Пассажир Тест')
other, _ = user('Другой Тест')

s, r = call('POST', '/routes', {'fromCity': 'Кишинёв', 'toCity': 'Бэлць', 'departureAt': dep,
                                'seatsTotal': 3, 'price': 180}, driver)
check('create route 201', s == 201 and r['freeSeats'] == 3 and r['driverName'] == 'Водитель Тест', (s, r))
rid = r['id']

s, b = call('POST', '/routes', {'fromCity': 'Кишинёв', 'toCity': 'кишинёв', 'departureAt': dep,
                                'seatsTotal': 3, 'price': 180}, driver)
check('same cities -> 400 VALIDATION_ERROR', s == 400 and b['error']['code'] == 'VALIDATION_ERROR', (s, b))
s, b = call('POST', '/routes', {'fromCity': 'Кишинёв', 'toCity': 'Орхей', 'departureAt': '2026-01-01T10:00:00',
                                'seatsTotal': 3, 'price': 180}, driver)
check('departure without offset -> 400', s == 400, (s, b))
s, b = call('POST', '/routes', {'fromCity': 'Кишинёв', 'toCity': 'Орхей', 'departureAt': dep,
                                'seatsTotal': 20, 'price': 180}, driver)
check('20 seats -> 400', s == 400, (s, b))

s, b = call('GET', f'/routes?from=КИШИНЁВ&to=бэлць&limit=100', token=passenger)
check('list filter ignores case (Cyrillic)', s == 200 and any(i['id'] == rid for i in b['items']), (s, b))
s, b = call('GET', '/routes?page=1&limit=1', token=passenger)
check('pagination shape', s == 200 and b['limit'] == 1 and len(b['items']) <= 1 and 'total' in b, (s, b))
s, b = call('GET', '/routes')
check('no token -> 401 UNAUTHORIZED', s == 401 and b['error']['code'] == 'UNAUTHORIZED', (s, b))
s, b = call('PUT', f'/routes/{rid}', {'fromCity': 'Кишинёв', 'toCity': 'Бэлць', 'departureAt': dep,
                                      'seatsTotal': 4, 'price': 170}, other)
check('foreign route PUT -> 403 FORBIDDEN', s == 403 and b['error']['code'] == 'FORBIDDEN', (s, b))
s, b = call('GET', '/routes/999999', token=passenger)
check('unknown route -> 404', s == 404 and b['error']['code'] == 'NOT_FOUND', (s, b))

if '--routes-only' not in sys.argv:
    s, b = call('POST', '/bookings', {'routeId': rid, 'seats': 2}, passenger)
    check('book 2 seats -> 201', s == 201 and b['status'] == 'active' and b['route']['freeSeats'] == 1, (s, b))
    bid = b['id'] if s == 201 else None
    s, b = call('POST', '/bookings', {'routeId': rid, 'seats': 2}, other)
    check('more than free -> 409 NOT_ENOUGH_SEATS seatsLeft=1',
          s == 409 and b['error']['code'] == 'NOT_ENOUGH_SEATS' and b['error']['details']['seatsLeft'] == 1, (s, b))
    s, b = call('POST', '/bookings', {'routeId': rid, 'seats': 1}, driver)
    check('own route -> 409 OWN_ROUTE', s == 409 and b['error']['code'] == 'OWN_ROUTE', (s, b))
    s, b = call('POST', '/bookings', {'routeId': 999999, 'seats': 1}, passenger)
    check('booking unknown route -> 404', s == 404, (s, b))
    s, b = call('POST', '/bookings', {'routeId': rid, 'seats': 0}, passenger)
    check('0 seats -> 400', s == 400, (s, b))
    s, b = call('DELETE', f'/routes/{rid}', token=driver)
    check('delete with bookings -> 409 ROUTE_HAS_BOOKINGS', s == 409 and b['error']['code'] == 'ROUTE_HAS_BOOKINGS', (s, b))
    s, b = call('GET', '/bookings', token=passenger)
    check('my bookings list', s == 200 and b['total'] >= 1 and b['items'][0]['route']['id'] == rid, (s, b))
    s, b = call('POST', f'/bookings/{bid}/cancel', token=other)
    check("someone else's booking -> 404", s == 404, (s, b))
    s, b = call('POST', f'/bookings/{bid}/cancel', token=passenger)
    check('cancel -> 200 cancelled, seats back', s == 200 and b['status'] == 'cancelled' and b['route']['freeSeats'] == 3, (s, b))
    s, b = call('GET', f'/users/{drv["id"]}', token=passenger)
    check('public profile without email', s == 200 and b['name'] == 'Водитель Тест' and 'email' not in b, (s, b))
    s, b = call('DELETE', f'/routes/{rid}', token=driver)
    check('delete after cancel -> 204', s == 204, (s, b))

print('\nFAILED: %d' % fails if fails else '\nall checks passed')
sys.exit(1 if fails else 0)
