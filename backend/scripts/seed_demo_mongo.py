"""Create a small demo MongoDB database to try DataFluent with.

Database: datafluent_demo_shop, with 5 related collections:
    categories, products, customers, orders, reviews

Usage (from backend/):
    .venv/Scripts/python scripts/seed_demo_mongo.py                     # local MongoDB
    .venv/Scripts/python scripts/seed_demo_mongo.py mongodb://host:27017  # another server

Re-running it drops and recreates the demo database.
"""

import random
import sys
from datetime import datetime, timedelta, timezone

from pymongo import MongoClient

DB_NAME = "datafluent_demo_shop"
random.seed(42)  # same data every run

CATEGORIES = [
    ("electronics", "Electronics"),
    ("home", "Home & Kitchen"),
    ("books", "Books"),
    ("sports", "Sports & Outdoors"),
    ("fashion", "Fashion"),
]

PRODUCTS = [
    ("Wireless Earbuds", "electronics", 4999, 120),
    ("Smart Watch", "electronics", 12999, 45),
    ("Bluetooth Speaker", "electronics", 6499, 80),
    ("Air Fryer", "home", 15999, 30),
    ("Non-stick Pan Set", "home", 7499, 60),
    ("Coffee Maker", "home", 9999, 25),
    ("Python Crash Course", "books", 2499, 200),
    ("Atomic Habits", "books", 1899, 150),
    ("Yoga Mat", "sports", 2999, 90),
    ("Cricket Bat", "sports", 8999, 35),
    ("Leather Jacket", "fashion", 18999, 20),
    ("Running Shoes", "fashion", 11999, 55),
]

CUSTOMERS = [
    ("Ayesha Khan", "Lahore"),
    ("Bilal Ahmed", "Karachi"),
    ("Fatima Ali", "Islamabad"),
    ("Hamza Tariq", "Lahore"),
    ("Zainab Hussain", "Faisalabad"),
    ("Usman Raza", "Karachi"),
    ("Mariam Iqbal", "Multan"),
    ("Ali Hassan", "Peshawar"),
]

STATUSES = ["delivered", "delivered", "delivered", "shipped", "processing", "cancelled"]
COMMENTS = {
    5: ["Excellent quality!", "Exactly as described.", "Loved it, would buy again."],
    4: ["Very good, fast delivery.", "Good value for money."],
    3: ["It's okay.", "Average, does the job."],
    2: ["Not great, expected better."],
    1: ["Stopped working after a week."],
}


def build(db):
    now = datetime.now(timezone.utc).replace(microsecond=0)

    categories = [{"slug": slug, "name": name} for slug, name in CATEGORIES]
    db.categories.insert_many(categories)
    category_ids = {c["slug"]: c["_id"] for c in categories}

    products = [
        {
            "name": name,
            "category_id": category_ids[slug],
            "price": price,  # in PKR
            "stock": stock,
            "rating": round(random.uniform(3.4, 4.9), 1),
            "created_at": now - timedelta(days=random.randint(60, 400)),
        }
        for name, slug, price, stock in PRODUCTS
    ]
    db.products.insert_many(products)

    customers = [
        {
            "name": name,
            "email": name.lower().replace(" ", ".") + "@example.com",
            "city": city,
            "joined_at": now - timedelta(days=random.randint(30, 500)),
        }
        for name, city in CUSTOMERS
    ]
    db.customers.insert_many(customers)

    orders = []
    for _ in range(25):
        items = [
            {"product_id": p["_id"], "name": p["name"], "quantity": random.randint(1, 3), "unit_price": p["price"]}
            for p in random.sample(products, random.randint(1, 3))
        ]
        orders.append({
            "customer_id": random.choice(customers)["_id"],
            "items": items,
            "total": sum(i["quantity"] * i["unit_price"] for i in items),
            "status": random.choice(STATUSES),
            "ordered_at": now - timedelta(days=random.randint(0, 180), hours=random.randint(0, 23)),
        })
    db.orders.insert_many(orders)

    reviews = []
    for _ in range(18):
        rating = random.choice([5, 5, 4, 4, 4, 3, 2, 1])
        reviews.append({
            "product_id": random.choice(products)["_id"],
            "customer_id": random.choice(customers)["_id"],
            "rating": rating,
            "comment": random.choice(COMMENTS[rating]),
            "created_at": now - timedelta(days=random.randint(0, 120)),
        })
    db.reviews.insert_many(reviews)

    db.products.create_index("category_id")
    db.orders.create_index("customer_id")
    db.reviews.create_index("product_id")


def main():
    uri = sys.argv[1] if len(sys.argv) > 1 else "mongodb://localhost:27017"
    client = MongoClient(uri, serverSelectionTimeoutMS=5000)
    client.drop_database(DB_NAME)
    db = client[DB_NAME]
    build(db)
    print(f"Created '{DB_NAME}':")
    for name in sorted(db.list_collection_names()):
        print(f"  {name:<11} {db[name].count_documents({})} documents")
    client.close()


if __name__ == "__main__":
    main()
