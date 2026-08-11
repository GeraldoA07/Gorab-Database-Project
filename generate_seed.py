from datetime import date, datetime, time, timedelta
from decimal import Decimal
from pathlib import Path
from typing import Optional, Union

import random
import string

from faker import Faker


OUTPUT_FILE = Path(__file__).with_name("seed.sql")

PASSENGER_COUNT = 60
DRIVER_COUNT = 60
PROMO_COUNT = 20
SHIFT_COUNT = 20
LOCATION_COUNT = 80
VEHICLE_COUNT = 60
SCHEDULE_COUNT = 120
EVALUATION_COUNT = 100
REQUEST_COUNT = 120
TRIP_COUNT = 100

fake = Faker("id_ID")
Faker.seed(2240)
random.seed(2240)


FIRST_NAMES = [
    "Michael",
    "Joshua",
    "Kevin",
    "Jonathan",
    "Felix",
    "Nicholas",
    "William",
    "Christian",
    "Vincent",
    "Calvin",
    "Nathan",
    "Daniel",
    "Samuel",
    "Albert",
    "Steven",
    "Jason",
    "Leonard",
    "Gabriel",
    "Raphael",
    "Andreas",
    "Jessica",
    "Michelle",
    "Catherine",
    "Stephanie",
    "Angelina",
    "Natalie",
    "Valerie",
    "Felicia",
    "Clarissa",
    "Amanda",
    "Audrey",
    "Caroline",
    "Monica",
    "Samantha",
    "Olivia",
    "Alicia",
    "Cindy",
    "Sharon",
    "Patricia",
    "Vanessa",
]

LAST_NAMES = [
    "Wijaya",
    "Santoso",
    "Saputra",
    "Gunawan",
    "Hartono",
    "Halim",
    "Setiawan",
    "Kusuma",
    "Hidayat",
    "Pratama",
    "Lesmana",
    "Nugroho",
    "Tanuwijaya",
    "Sutanto",
    "Fernando",
    "Budiman",
    "Jonathan",
    "Susanto",
    "Wibowo",
    "Tjahjadi",
]


def trim(value: str, max_length: int) -> str:
    return value[:max_length]


used_names = set()


def make_name() -> str:
    while True:

        first = random.choice(FIRST_NAMES)
        last = random.choice(LAST_NAMES)

        full_name = trim(
            f"{first} {last}",
            30,
        )
        if full_name not in used_names:
            used_names.add(full_name)
            return full_name
        if random.random() < 0.08:
            return full_name
        
used_emails = set()


def generate_email(full_name: str, number: int) -> str:
    first_name = (
        full_name.split()[0]
        .lower()
    )
    email = f"{first_name}{number:03d}@gmail.com"
    while email in used_emails:
        number += 1
        email = f"{first_name}{number:03d}@gmail.com"

    used_emails.add(email)

    return email

def generate_sim(index: int) -> str:
    part1 = f"{1000 + (index % 9000):04d}"
    part2 = f"{2000 + (index * 3 % 8000):04d}"
    part3 = f"{100000 + (index * 17 % 900000):06d}"

    return f"{part1}-{part2}-{part3}"


def generate_plate_number() -> str:
    front_letters = ["B", "D", "F", "L", "AB", "H", "Z"]

    front = random.choice(front_letters)

    middle_length = random.randint(1, 4)
    middle = "".join(random.choices(string.digits, k=middle_length))

    back_length = random.randint(1, 3)
    back = "".join(random.choices(string.ascii_uppercase, k=back_length))

    return f"{front} {middle} {back}"


def sql_string(value: Optional[object]) -> str:
    if value is None:
        return "NULL"

    if isinstance(value, (date, datetime, time)):
        return f"'{value}'"

    return "'" + str(value).replace("\\", "\\\\").replace("'", "''") + "'"


def sql_decimal(value: Union[Decimal, int, float]) -> str:
    return f"{Decimal(value):.2f}"


def format_value(value: Optional[object]) -> str:
    if value is None:
        return "NULL"

    if isinstance(value, Decimal):
        return sql_decimal(value)

    if isinstance(value, (int, float)):
        return str(value)

    return sql_string(value)


def emit_insert(
    table: str,
    columns: list[str],
    rows: list[tuple[object, ...]],
) -> str:

    lines = [f"INSERT INTO {table} ({', '.join(columns)}) VALUES"]

    values = []

    for row in rows:
        values.append(
            "    ("
            + ", ".join(format_value(value) for value in row)
            + ")"
        )

    return "\n".join(lines) + "\n" + ",\n".join(values) + ";\n"


def build_pengguna():

    passengers = []
    drivers = []

    rows = []

    # penumpang
    for i in range(1, PASSENGER_COUNT + 1):

        full_name = make_name()

        email = generate_email(
            full_name,
            i,
        )

        passengers.append(email)

        rows.append(
            (
                email,

                fake.password(
                    length=12,
                    special_chars=True,
                    digits=True,
                    upper_case=True,
                    lower_case=True,
                ),

                full_name,

                fake.date_between(
                    date(1980, 1, 1),
                    date(2007, 12, 31),
                ),
            )
        )

    # pengemudi
    for i in range(1, DRIVER_COUNT + 1):

        full_name = make_name()

        email = generate_email(
            full_name,
            i + 100,
        )

        drivers.append(email)

        rows.append(
            (
                email,

                fake.password(
                    length=12,
                    special_chars=True,
                    digits=True,
                    upper_case=True,
                    lower_case=True,
                ),

                full_name,

                fake.date_between(
                    date(1975, 1, 1),
                    date(2004, 12, 31),
                ),
            )
        )

    return rows, passengers, drivers


def build_roles(passengers, drivers):

    return {
        "Penumpang": [
            (email,)
            for email in passengers
        ],

        "Pengemudi": [
            (
                email,
                generate_sim(index),
            )
            for index, email in enumerate(drivers, start=1)
        ],
    }


def build_nomor_pengguna(users):
    rows = []
    used_numbers = set()
    for email in users:
        while True:
            number = "08" + "".join(
                random.choices(string.digits, k=10)
            )
            if number not in used_numbers:
                used_numbers.add(number)
                break
        rows.append(
            (
                email,
                number,
            )
        )
    extra_users = [
        users[0],
        users[PASSENGER_COUNT],
    ]

    for email in extra_users:
        while True:
            number = "08" + "".join(
                random.choices(string.digits, k=10)
            )
            if number not in used_numbers:
                used_numbers.add(number)
                break
        rows.append(
            (
                email,
                number,
            )
        )
    return rows


def build_promos():

    promo_data = [
        ("GORAB HEMAT", 5000),
        ("GORAB KAMPUS", 7000),
        ("FLASH SALE GORAB", 12000),
        ("GORAB MALAM", 8000),
        ("HUJAN DISKON", 10000),
        ("WEEKEND GORAB", 9000),
        ("PENGGUNA BARU", 15000),
        ("HEMAT PULANG", 6000),
        ("JAM SIBUK", 7000),
        ("LOYAL CUSTOMER", 11000),
        ("SUPER DISKON", 13000),
        ("GORAB EXPRESS", 5000),
        ("ANTI BOROS", 8000),
        ("DISKON KANTOR", 10000),
        ("LATE NIGHT DEAL", 9000),
        ("HEMAT BANDUNG", 6000),
        ("PELAJAR UNTUNG", 7000),
        ("TRAVEL EASY", 12000),
        ("MOBIL MURAH", 10000),
        ("IRIT MAKSIMAL", 15000),
    ]

    rows = []

    for i, (name, discount) in enumerate(
        promo_data,
        start=1,
    ):

        rows.append(
            (
                i,
                trim(name, 30),
                Decimal(discount),
            )
        )

    return rows


def build_shifts():

    starts = [
        time(5, 0),
        time(6, 0),
        time(7, 0),
        time(8, 0),
        time(9, 0),
        time(10, 0),
        time(11, 0),
        time(12, 0),
        time(13, 0),
        time(14, 0),
        time(15, 0),
        time(16, 0),
        time(17, 0),
        time(18, 0),
        time(19, 0),
        time(20, 0),
        time(21, 0),
        time(22, 0),
        time(23, 0),
        time(0, 0),
    ]

    rows = []

    for i, start in enumerate(starts, start=1):

        start_dt = datetime.combine(
            date(2026, 1, 1),
            start,
        )

        end_dt = start_dt + timedelta(hours=4)

        rows.append(
            (
                i,
                start_dt.time(),
                end_dt.time(),
            )
        )

    return rows


def build_locations():

    provinces = [
        "Jawa Barat",
        "DKI Jakarta",
        "Banten",
        "Jawa Tengah",
        "DI Yogyakarta",
    ]

    cities = [
        "Bandung",
        "Jakarta",
        "Tangerang",
        "Semarang",
        "Yogyakarta",
        "Bekasi",
        "Depok",
        "Bogor",
    ]

    roads = [
        "Dago",
        "Sudirman",
        "Asia Afrika",
        "Cihampelas",
        "Ganesha",
        "Merdeka",
        "Setiabudi",
        "Dipatiukur",
        "Pasteur",
        "Braga",
    ]

    rows = []

    for i in range(1, LOCATION_COUNT + 1):

        road = roads[(i - 1) % len(roads)]
        city = cities[(i - 1) % len(cities)]
        province = provinces[(i - 1) % len(provinces)]

        rows.append(
            (
                i,
                trim(
                    f"Jl. {road} No. {10 + i}, {city}",
                    100,
                ),
                province,
                city,
                trim(road, 20),
            )
        )

    return rows


def build_vehicles(drivers):

    types = [
        ("Motor", 1),
        ("Mobil", 4),
        ("Mobil XL", 6),
    ]

    rows = []
    used_plates = set()

    for i in range(1, VEHICLE_COUNT + 1):

        while True:

            plate = generate_plate_number()

            if plate not in used_plates:
                used_plates.add(plate)
                break

        vehicle_type, capacity = types[(i - 1) % len(types)]

        owner_index = (
            0
            if i in (1, 2)
            else (i - 1) % len(drivers)
        )

        rows.append(
            (
                plate,
                vehicle_type,
                capacity,
                drivers[owner_index],
            )
        )

    return rows


def build_schedules(drivers):

    pairs = [
        (drivers[0], 1),
        (drivers[0], 2),
        (drivers[1], 1),
    ]

    seen = set(pairs)

    driver_index = 0
    shift_id = 1

    while len(pairs) < SCHEDULE_COUNT:

        pair = (
            drivers[driver_index % len(drivers)],
            shift_id,
        )

        if pair not in seen:
            pairs.append(pair)
            seen.add(pair)

        driver_index += 1
        shift_id = (shift_id % (SHIFT_COUNT - 1)) + 1

    return pairs


def build_evaluations(schedules):

    rows = []

    for i, (driver_email, shift_id) in enumerate(
        schedules[:EVALUATION_COUNT],
        start=1,
    ):

        if i in (3, 37, 79):

            status = "tidak hadir"
            duration = 0
            score = None

        else:

            status = "hadir"
            duration = 180 + (i % 5) * 30

            if i == 1:
                score = 98

            elif i == 2:
                score = 35

            else:
                score = 55 + (i * 7) % 43

        rows.append(
            (
                i,
                driver_email,
                shift_id,
                status,
                duration,
                score,
            )
        )

    return rows


def build_requests(passengers, drivers, locations):

    statuses = (
        ["ACCEPTED"] * TRIP_COUNT
        + ["PENDING"] * 8
        + ["CANCELLED"] * 6
        + ["DECLINED"] * 6
    )

    base_time = datetime(2026, 4, 1, 7, 0, 0)

    rows = []

    for i, status in enumerate(statuses, start=1):

        passenger = (
            passengers[0]
            if i in (1, 101)
            else passengers[(i - 1) % len(passengers)]
        )

        driver = (
            drivers[(i - 1) % len(drivers)]
            if status == "ACCEPTED"
            else None
        )

        pickup = locations[(i - 1) % len(locations)][1]
        destination = locations[i % len(locations)][1]

        rows.append(
            (
                i,
                pickup,
                destination,
                base_time + timedelta(minutes=18 * i),
                status,
                passenger,
                driver,
            )
        )

    return rows


def location_id_by_address(locations):
    return {
        address: location_id
        for location_id, address, *_ in locations
    }


def build_trips():

    rows = []

    base_time = datetime(2026, 4, 1, 7, 15, 0)

    for i in range(1, TRIP_COUNT + 1):

        if i <= 60:

            status = "COMPLETED"

            end_time = (
                base_time
                + timedelta(
                    minutes=18 * i + 25 + (i % 30)
                )
            )

        elif i <= 80:

            status = "ONGOING"
            end_time = None

        else:

            status = "CANCELLED"

            end_time = (
                base_time
                + timedelta(minutes=18 * i + 8)
            )

        start_time = (
            base_time
            + timedelta(minutes=18 * i)
        )

        if i in (1, 2, 3, 4):

            promo_id = 1

        elif i % 3 == 0:

            promo_id = (i % PROMO_COUNT) + 1

        else:

            promo_id = None

        rows.append(
            (
                i,
                start_time,
                end_time,
                status,
                i,
                promo_id,
            )
        )

    return rows


def build_payments():

    methods = [
        "cash",
        "transfer",
        "e-wallet",
    ]

    rows = []

    for i in range(1, 61):

        base_total = Decimal(
            18000 + (i % 15) * 3500
        )

        rows.append(
            (
                i,
                methods[(i - 1) % len(methods)],
                base_total,
                i,
            )
        )

    return rows


def build_ratings():

    rows = []

    comments = [
        "Pengemudi ramah",
        "Mobil bersih",
        "Rute efisien",
        "Datang terlambat",
        "Perjalanan nyaman",
        None,
    ]

    for i in range(1, 51):

        if i == 1:

            score = 1
            comment = "Pengemudi terlambat"

        elif i == 2:

            score = 5
            comment = "Sangat nyaman"

        elif i == 3:

            score = 4
            comment = None

        else:

            score = 2 + (i % 4)
            comment = comments[(i - 1) % len(comments)]

        rows.append(
            (
                i,
                score,
                comment,
                i,
            )
        )

    return rows


def build_trip_locations(requests, locations):

    rows = []
    id_by_address = location_id_by_address(locations)
    request_by_id = {
        request[0]: request
        for request in requests
    }

    for trip_id in range(1, TRIP_COUNT + 1):
        request = request_by_id[trip_id]
        pickup_id = id_by_address[request[1]]
        destination_id = id_by_address[request[2]]

        if trip_id in (1, 25, 50):
            middle_id = ((trip_id + 11) % LOCATION_COUNT) + 1
            if middle_id in (pickup_id, destination_id):
                middle_id = (middle_id % LOCATION_COUNT) + 1

            rows.append(
                (
                    trip_id,
                    1,
                    pickup_id,
                )
            )
            rows.append(
                (
                    trip_id,
                    2,
                    middle_id,
                )
            )
            rows.append(
                (
                    trip_id,
                    3,
                    destination_id,
                )
            )
        else:
            rows.append(
                (
                    trip_id,
                    1,
                    pickup_id,
                )
            )
            rows.append(
                (
                    trip_id,
                    2,
                    destination_id,
                )
            )

    return rows


def main():

    pengguna, passengers, drivers = build_pengguna()

    role_rows = build_roles(
        passengers,
        drivers,
    )

    users = passengers + drivers

    schedules = build_schedules(drivers)
    locations = build_locations()
    requests = build_requests(passengers, drivers, locations)

    sections = [
        "-- Seed data generated by generate_seed.py",
        "-- Target DBMS: MariaDB 10.6.2+",
        "USE gorab;",
        "SET FOREIGN_KEY_CHECKS = 0;",
        "TRUNCATE TABLE LokasiTrip;",
        "TRUNCATE TABLE Rating;",
        "TRUNCATE TABLE Pembayaran;",
        "TRUNCATE TABLE Trip;",
        "TRUNCATE TABLE PermintaanPerjalanan;",
        "TRUNCATE TABLE Evaluasi;",
        "TRUNCATE TABLE Jadwal;",
        "TRUNCATE TABLE Kendaraan;",
        "TRUNCATE TABLE NomorPengguna;",
        "TRUNCATE TABLE Pengemudi;",
        "TRUNCATE TABLE Penumpang;",
        "TRUNCATE TABLE Lokasi;",
        "TRUNCATE TABLE Shift;",
        "TRUNCATE TABLE Promo;",
        "TRUNCATE TABLE Pengguna;",
        "SET FOREIGN_KEY_CHECKS = 1;",
        emit_insert(
            "Pengguna",
            [
                "email",
                "password",
                "nama_lengkap",
                "tanggal_lahir",
            ],
            pengguna,
        ),
        emit_insert(
            "Penumpang",
            ["email"],
            role_rows["Penumpang"],
        ),
        emit_insert(
            "Pengemudi",
            ["email", "no_SIM"],
            role_rows["Pengemudi"],
        ),
        emit_insert(
            "NomorPengguna",
            ["email", "no_telp"],
            build_nomor_pengguna(users),
        ),
        emit_insert(
            "Promo",
            ["id_promo", "nama", "diskon"],
            build_promos(),
        ),
        emit_insert(
            "Shift",
            [
                "id_shift",
                "waktu_mulai",
                "waktu_selesai",
            ],
            build_shifts(),
        ),
        emit_insert(
            "Lokasi",
            [
                "id_lokasi",
                "alamat",
                "provinsi",
                "kota",
                "nama_jalan",
            ],
            locations,
        ),
        emit_insert(
            "Kendaraan",
            [
                "plat_nomor",
                "tipe_kendaraan",
                "kapasitas_penumpang",
                "email_pengemudi",
            ],
            build_vehicles(drivers),
        ),
        emit_insert(
            "Jadwal",
            [
                "email_pengemudi",
                "id_shift",
            ],
            schedules,
        ),
        emit_insert(
            "Evaluasi",
            [
                "id_evaluasi",
                "email_pengemudi",
                "id_shift",
                "status_kehadiran",
                "durasi_kerja",
                "penilaian",
            ],
            build_evaluations(schedules),
        ),
        emit_insert(
            "PermintaanPerjalanan",
            [
                "id_permintaan",
                "lokasi_penjemputan",
                "lokasi_tujuan",
                "waktu_permintaan",
                "status",
                "email_penumpang",
                "email_pengemudi",
            ],
            requests,
        ),
        emit_insert(
            "Trip",
            [
                "id_trip",
                "waktu_mulai",
                "waktu_selesai",
                "status",
                "id_permintaan",
                "id_promo",
            ],
            build_trips(),
        ),
        emit_insert(
            "Pembayaran",
            [
                "id_pembayaran",
                "metode_pembayaran",
                "total_pembayaran",
                "id_trip",
            ],
            build_payments(),
        ),
        emit_insert(
            "Rating",
            [
                "id_rating",
                "skor",
                "komentar",
                "id_trip",
            ],
            build_ratings(),
        ),
        emit_insert(
            "LokasiTrip",
            [
                "id_trip",
                "no_urut",
                "id_lokasi",
            ],
            build_trip_locations(requests, locations),
        ),
    ]

    OUTPUT_FILE.write_text(
        "\n".join(sections),
        encoding="utf-8",
    )

    print(f"Seed data written to {OUTPUT_FILE}")


if __name__ == "__main__":
    main()
