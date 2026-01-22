#!/usr/bin/env python3
# ═══════════════════════════════════════════════════════════════════════════════
# Synthetic Data Generator for MDM Demo
# ═══════════════════════════════════════════════════════════════════════════════
# Generates realistic customer and product data with intentional duplicates
# and variations to simulate real-world MDM challenges.
# ═══════════════════════════════════════════════════════════════════════════════

import random
import string
import hashlib
import uuid
from datetime import datetime, timedelta
from typing import List, Dict, Any, Tuple, Optional
import json

# Try to import Snowpark for Snowflake execution
try:
    from snowflake.snowpark import Session
    from snowflake.snowpark.functions import col, lit
    SNOWPARK_AVAILABLE = True
except ImportError:
    SNOWPARK_AVAILABLE = False


class SyntheticDataGenerator:
    """
    Generates synthetic customer and product data for MDM demonstration.
    
    Creates realistic data with:
    - Intentional duplicates (cross-system and within-system)
    - Name variations (typos, abbreviations, formatting)
    - Address variations
    - Missing/incomplete data
    - Conflicting values across systems
    """
    
    # ═══════════════════════════════════════════════════════════════════════════
    # Reference Data
    # ═══════════════════════════════════════════════════════════════════════════
    
    FIRST_NAMES = [
        "James", "Mary", "John", "Patricia", "Robert", "Jennifer", "Michael",
        "Linda", "William", "Elizabeth", "David", "Barbara", "Richard", "Susan",
        "Joseph", "Jessica", "Thomas", "Sarah", "Charles", "Karen", "Christopher",
        "Nancy", "Daniel", "Lisa", "Matthew", "Betty", "Anthony", "Margaret",
        "Mark", "Sandra", "Donald", "Ashley", "Steven", "Kimberly", "Paul",
        "Emily", "Andrew", "Donna", "Joshua", "Michelle", "Kenneth", "Dorothy"
    ]
    
    LAST_NAMES = [
        "Smith", "Johnson", "Williams", "Brown", "Jones", "Garcia", "Miller",
        "Davis", "Rodriguez", "Martinez", "Hernandez", "Lopez", "Gonzalez",
        "Wilson", "Anderson", "Thomas", "Taylor", "Moore", "Jackson", "Martin",
        "Lee", "Perez", "Thompson", "White", "Harris", "Sanchez", "Clark",
        "Ramirez", "Lewis", "Robinson", "Walker", "Young", "Allen", "King"
    ]
    
    COMPANY_PREFIXES = [
        "Acme", "Global", "United", "National", "American", "Pacific",
        "Atlantic", "Continental", "Premier", "Elite", "Advanced", "Pro",
        "Tech", "Modern", "Dynamic", "Innovative", "Strategic", "Prime",
        "Apex", "Summit", "Pinnacle", "Superior", "Quality", "Precision"
    ]
    
    COMPANY_SUFFIXES = [
        "Industries", "Corporation", "Company", "Enterprises", "Holdings",
        "Group", "Solutions", "Systems", "Services", "Technologies", "Inc",
        "LLC", "Associates", "Partners", "International", "Consulting"
    ]
    
    COMPANY_TYPES = [
        "Construction", "Manufacturing", "Plumbing", "HVAC", "Electrical",
        "Building", "Supply", "Contracting", "Development", "Engineering",
        "Industrial", "Commercial", "Residential", "Mechanical"
    ]
    
    STREET_TYPES = [
        "Street", "Avenue", "Boulevard", "Road", "Drive", "Lane", "Court",
        "Way", "Place", "Circle", "Parkway", "Highway"
    ]
    
    STREET_NAMES = [
        "Main", "Oak", "Maple", "Cedar", "Pine", "Elm", "Washington",
        "Lincoln", "Park", "Lake", "Hill", "River", "Spring", "Valley",
        "Highland", "Forest", "Meadow", "Sunset", "Industrial", "Commerce"
    ]
    
    CITIES_BY_STATE = {
        "CA": ["Los Angeles", "San Francisco", "San Diego", "San Jose", "Sacramento"],
        "TX": ["Houston", "Dallas", "Austin", "San Antonio", "Fort Worth"],
        "NY": ["New York", "Buffalo", "Rochester", "Albany", "Syracuse"],
        "FL": ["Miami", "Orlando", "Tampa", "Jacksonville", "Fort Lauderdale"],
        "IL": ["Chicago", "Aurora", "Naperville", "Joliet", "Rockford"],
        "PA": ["Philadelphia", "Pittsburgh", "Allentown", "Erie", "Reading"],
        "AZ": ["Phoenix", "Tucson", "Mesa", "Scottsdale", "Chandler"],
        "GA": ["Atlanta", "Augusta", "Columbus", "Savannah", "Athens"],
        "NC": ["Charlotte", "Raleigh", "Durham", "Greensboro", "Winston-Salem"],
        "OH": ["Columbus", "Cleveland", "Cincinnati", "Toledo", "Akron"]
    }
    
    INDUSTRIES = [
        "Construction", "Manufacturing", "Wholesale Trade", "Retail Trade",
        "Real Estate", "Professional Services", "Healthcare", "Education",
        "Transportation", "Utilities", "Government", "Non-Profit"
    ]
    
    # Product categories for building materials
    PRODUCT_CATEGORIES = {
        "PLUMBING": {
            "L2": ["Pipes & Fittings", "Valves", "Fixtures", "Water Heaters", "Pumps"],
            "L3": ["Copper Pipe", "PVC Pipe", "Ball Valves", "Gate Valves", "Faucets"]
        },
        "HVAC": {
            "L2": ["Air Conditioning", "Heating", "Ventilation", "Controls", "Ductwork"],
            "L3": ["AC Units", "Furnaces", "Thermostats", "Vents", "Filters"]
        },
        "ELECTRICAL": {
            "L2": ["Wire & Cable", "Conduit", "Switches", "Outlets", "Panels"],
            "L3": ["Romex", "THHN Wire", "EMT Conduit", "GFCI Outlets", "Circuit Breakers"]
        },
        "BUILDING_MATERIALS": {
            "L2": ["Lumber", "Drywall", "Insulation", "Roofing", "Siding"],
            "L3": ["2x4 Studs", "Plywood", "Shingles", "Vinyl Siding", "Fiberglass Batt"]
        }
    }
    
    MANUFACTURERS = [
        "Kohler", "Moen", "Delta", "American Standard", "Trane", "Carrier",
        "Lennox", "Rheem", "Eaton", "Siemens", "Square D", "Leviton",
        "Owens Corning", "Johns Manville", "CertainTeed", "GAF"
    ]
    
    SUPPLIERS = ["FERGUSON", "HDSUPPLY", "GRAINGER", "FASTENAL", "APPLIED"]
    
    # ═══════════════════════════════════════════════════════════════════════════
    # Initialization
    # ═══════════════════════════════════════════════════════════════════════════
    
    def __init__(self, seed: int = 42):
        """Initialize the generator with a random seed for reproducibility."""
        random.seed(seed)
        self.generated_companies: List[Dict] = []
        self.generated_products: List[Dict] = []
    
    # ═══════════════════════════════════════════════════════════════════════════
    # Name Variation Methods
    # ═══════════════════════════════════════════════════════════════════════════
    
    def generate_company_name(self) -> str:
        """Generate a realistic company name."""
        pattern = random.choice([1, 2, 3, 4])
        
        if pattern == 1:
            # Prefix + Type + Suffix: "Acme Construction Inc"
            return f"{random.choice(self.COMPANY_PREFIXES)} {random.choice(self.COMPANY_TYPES)} {random.choice(self.COMPANY_SUFFIXES)}"
        elif pattern == 2:
            # LastName + Type: "Johnson Plumbing"
            return f"{random.choice(self.LAST_NAMES)} {random.choice(self.COMPANY_TYPES)}"
        elif pattern == 3:
            # Prefix + Suffix: "Global Industries"
            return f"{random.choice(self.COMPANY_PREFIXES)} {random.choice(self.COMPANY_SUFFIXES)}"
        else:
            # City + Type + Suffix: "Houston Construction LLC"
            state = random.choice(list(self.CITIES_BY_STATE.keys()))
            city = random.choice(self.CITIES_BY_STATE[state])
            return f"{city} {random.choice(self.COMPANY_TYPES)} {random.choice(self.COMPANY_SUFFIXES)}"
    
    def create_name_variation(self, name: str) -> str:
        """Create a realistic variation of a company name."""
        variation_type = random.choice([
            "abbreviation", "typo", "case", "suffix", "punctuation", "word_order"
        ])
        
        if variation_type == "abbreviation":
            # "Corporation" -> "Corp", "Industries" -> "Ind"
            abbreviations = {
                "Corporation": "Corp", "Company": "Co", "Industries": "Ind",
                "Incorporated": "Inc", "Limited": "Ltd", "International": "Intl",
                "Manufacturing": "Mfg", "Construction": "Const", "Services": "Svcs"
            }
            result = name
            for full, abbr in abbreviations.items():
                if full in name:
                    result = name.replace(full, abbr)
                    break
            return result
        
        elif variation_type == "typo":
            # Introduce a random typo
            if len(name) > 5:
                pos = random.randint(2, len(name) - 3)
                chars = list(name)
                # Swap two adjacent characters
                chars[pos], chars[pos + 1] = chars[pos + 1], chars[pos]
                return ''.join(chars)
            return name
        
        elif variation_type == "case":
            return random.choice([name.upper(), name.lower(), name.title()])
        
        elif variation_type == "suffix":
            # Add or remove suffix
            suffixes = [" Inc", " Inc.", " LLC", " Corp", ""]
            for suffix in suffixes:
                if name.endswith(suffix) and suffix:
                    return name[:-len(suffix)]
            return name + random.choice([" Inc", " LLC", " Corp"])
        
        elif variation_type == "punctuation":
            # Add/remove periods, commas
            return name.replace(".", "").replace(",", "")
        
        else:  # word_order
            words = name.split()
            if len(words) >= 2:
                # Swap first two words
                words[0], words[1] = words[1], words[0]
                return ' '.join(words)
            return name
    
    def create_address_variation(self, street: str) -> str:
        """Create a realistic variation of a street address."""
        variations = [
            ("Street", "St"), ("Avenue", "Ave"), ("Boulevard", "Blvd"),
            ("Road", "Rd"), ("Drive", "Dr"), ("Lane", "Ln"),
            ("North", "N"), ("South", "S"), ("East", "E"), ("West", "W")
        ]
        
        result = street
        for full, abbr in variations:
            if random.random() > 0.5:
                if full in result:
                    result = result.replace(full, abbr)
                elif abbr in result:
                    result = result.replace(abbr, full)
        
        return result
    
    def create_phone_variation(self, phone: str) -> str:
        """Create a variation of a phone number."""
        # Remove all non-digits
        digits = ''.join(filter(str.isdigit, phone))
        
        format_type = random.choice([1, 2, 3, 4])
        if len(digits) >= 10:
            area = digits[:3]
            exchange = digits[3:6]
            number = digits[6:10]
            
            if format_type == 1:
                return f"({area}) {exchange}-{number}"
            elif format_type == 2:
                return f"{area}-{exchange}-{number}"
            elif format_type == 3:
                return f"{area}.{exchange}.{number}"
            else:
                return f"{area}{exchange}{number}"
        return phone
    
    def create_email_variation(self, company_name: str, domain: str = None) -> str:
        """Create a realistic email address for a company."""
        # Clean company name for email
        clean_name = company_name.lower()
        for word in ["inc", "llc", "corp", "corporation", "company", "industries"]:
            clean_name = clean_name.replace(word, "")
        clean_name = clean_name.strip().replace(" ", "")[:15]
        
        if not domain:
            domain = f"{clean_name}.com"
        
        prefixes = ["info", "sales", "contact", "admin", "office", "support"]
        return f"{random.choice(prefixes)}@{domain}"
    
    # ═══════════════════════════════════════════════════════════════════════════
    # Customer Generation
    # ═══════════════════════════════════════════════════════════════════════════
    
    def generate_customer_base(self, count: int = 12000) -> List[Dict]:
        """
        Generate base customer records that will be split across systems.
        
        Args:
            count: Number of unique customers to generate
            
        Returns:
            List of customer dictionaries
        """
        customers = []
        
        for i in range(count):
            state = random.choice(list(self.CITIES_BY_STATE.keys()))
            city = random.choice(self.CITIES_BY_STATE[state])
            
            company_name = self.generate_company_name()
            street_num = random.randint(100, 9999)
            street = f"{street_num} {random.choice(self.STREET_NAMES)} {random.choice(self.STREET_TYPES)}"
            
            area_code = random.choice(["212", "310", "415", "512", "713", "404", "305", "602", "503", "206"])
            phone = f"({area_code}) {random.randint(200, 999)}-{random.randint(1000, 9999)}"
            
            customer = {
                "base_id": str(uuid.uuid4()),
                "company_name": company_name,
                "street": street,
                "city": city,
                "state": state,
                "postal_code": f"{random.randint(10000, 99999)}",
                "country": "USA",
                "phone": phone,
                "email": self.create_email_variation(company_name),
                "website": f"www.{company_name.lower().replace(' ', '').replace(',', '')[:20]}.com",
                "industry": random.choice(self.INDUSTRIES),
                "employees": random.choice([10, 25, 50, 100, 250, 500, 1000, 2500, 5000]),
                "annual_revenue": random.choice([100000, 500000, 1000000, 5000000, 10000000, 50000000]),
                "customer_type": random.choice(["DIRECT", "DISTRIBUTOR", "OEM", "GOVERNMENT"]),
                "created_date": (datetime.now() - timedelta(days=random.randint(30, 1825))).isoformat()
            }
            customers.append(customer)
        
        self.generated_companies = customers
        return customers
    
    def generate_salesforce_records(
        self, 
        customers: List[Dict], 
        include_rate: float = 0.85,
        variation_rate: float = 0.3
    ) -> List[Dict]:
        """
        Generate Salesforce Account records from base customers.
        
        Args:
            customers: Base customer list
            include_rate: Percentage of customers to include in Salesforce
            variation_rate: Percentage of included customers with data variations
            
        Returns:
            List of Salesforce account records
        """
        sf_records = []
        
        for customer in customers:
            if random.random() > include_rate:
                continue
            
            # Create base record
            record = {
                "ACCOUNT_ID": f"001{str(uuid.uuid4())[:15].upper()}",
                "ACCOUNT_NAME": customer["company_name"],
                "BILLING_STREET": customer["street"],
                "BILLING_CITY": customer["city"],
                "BILLING_STATE": customer["state"],
                "BILLING_POSTAL_CODE": customer["postal_code"],
                "BILLING_COUNTRY": customer["country"],
                "PHONE": customer["phone"],
                "EMAIL": customer["email"],
                "WEBSITE": customer["website"],
                "INDUSTRY": customer["industry"],
                "NUMBER_OF_EMPLOYEES": customer["employees"],
                "ANNUAL_REVENUE": customer["annual_revenue"],
                "ACCOUNT_TYPE": customer["customer_type"],
                "CREATED_DATE": customer["created_date"],
                "LAST_MODIFIED_DATE": datetime.now().isoformat(),
                "_BASE_ID": customer["base_id"],  # For matching validation
                "_SOURCE_SYSTEM": "SALESFORCE",
                "_SOURCE_ID": customer["base_id"],
                "_LOADED_AT": datetime.now().isoformat(),
                "_IS_CURRENT": True,
                "_VERSION": 1
            }
            
            # Apply variations
            if random.random() < variation_rate:
                variation_types = random.sample(
                    ["name", "address", "phone", "email"],
                    k=random.randint(1, 2)
                )
                
                if "name" in variation_types:
                    record["ACCOUNT_NAME"] = self.create_name_variation(record["ACCOUNT_NAME"])
                if "address" in variation_types:
                    record["BILLING_STREET"] = self.create_address_variation(record["BILLING_STREET"])
                if "phone" in variation_types:
                    record["PHONE"] = self.create_phone_variation(record["PHONE"])
                if "email" in variation_types:
                    record["EMAIL"] = self.create_email_variation(record["ACCOUNT_NAME"])
            
            # Calculate row hash
            record["_ROW_HASH"] = hashlib.sha256(
                json.dumps({k: v for k, v in record.items() if not k.startswith("_")}, 
                          sort_keys=True).encode()
            ).hexdigest()
            
            sf_records.append(record)
        
        return sf_records
    
    def generate_oracle_records(
        self, 
        customers: List[Dict], 
        include_rate: float = 0.80,
        variation_rate: float = 0.35
    ) -> List[Dict]:
        """
        Generate Oracle Customer records from base customers.
        
        Args:
            customers: Base customer list
            include_rate: Percentage of customers to include in Oracle
            variation_rate: Percentage of included customers with data variations
            
        Returns:
            List of Oracle customer records
        """
        oracle_records = []
        
        for customer in customers:
            if random.random() > include_rate:
                continue
            
            # Create base record with Oracle-specific fields
            record = {
                "ORACLE_CUSTOMER_ID": str(random.randint(100000, 999999)),
                "CUSTOMER_NUMBER": f"CUST-{random.randint(10000, 99999)}",
                "CUSTOMER_NAME": customer["company_name"],
                "ADDRESS_LINE1": customer["street"],
                "ADDRESS_LINE2": None,
                "CITY": customer["city"],
                "STATE_PROVINCE": customer["state"],
                "POSTAL_CODE": customer["postal_code"],
                "COUNTRY": customer["country"],
                "PHONE_NUMBER": customer["phone"],
                "FAX_NUMBER": None,
                "EMAIL_ADDRESS": customer["email"],
                "CUSTOMER_TYPE": random.choice(["DIRECT", "DISTRIBUTOR", "OEM", "GOVERNMENT", "INTERNAL"]),
                "CREDIT_CLASSIFICATION": random.choice(["EXCELLENT", "GOOD", "FAIR", "POOR"]),
                "CREDIT_LIMIT": random.choice([10000, 25000, 50000, 100000, 250000, 500000]),
                "PAYMENT_TERMS": random.choice(["NET30", "NET45", "NET60", "NET90"]),
                "TAX_ID": f"{random.randint(10, 99)}-{random.randint(1000000, 9999999)}",
                "DUNS_NUMBER": f"{random.randint(100000000, 999999999)}",
                "ACCOUNT_ESTABLISHED_DATE": customer["created_date"][:10],
                "CREATION_DATE": customer["created_date"],
                "LAST_UPDATE_DATE": datetime.now().isoformat(),
                "STATUS": "A",
                "_BASE_ID": customer["base_id"],
                "_SOURCE_SYSTEM": "ORACLE_ERP",
                "_SOURCE_ID": customer["base_id"],
                "_LOADED_AT": datetime.now().isoformat(),
                "_IS_CURRENT": True,
                "_VERSION": 1
            }
            
            # Apply variations
            if random.random() < variation_rate:
                variation_types = random.sample(
                    ["name", "address", "phone", "email"],
                    k=random.randint(1, 2)
                )
                
                if "name" in variation_types:
                    record["CUSTOMER_NAME"] = self.create_name_variation(record["CUSTOMER_NAME"])
                if "address" in variation_types:
                    record["ADDRESS_LINE1"] = self.create_address_variation(record["ADDRESS_LINE1"])
                if "phone" in variation_types:
                    record["PHONE_NUMBER"] = self.create_phone_variation(record["PHONE_NUMBER"])
                if "email" in variation_types:
                    record["EMAIL_ADDRESS"] = self.create_email_variation(record["CUSTOMER_NAME"])
            
            # Calculate row hash
            record["_ROW_HASH"] = hashlib.sha256(
                json.dumps({k: v for k, v in record.items() if not k.startswith("_")}, 
                          sort_keys=True, default=str).encode()
            ).hexdigest()
            
            oracle_records.append(record)
        
        return oracle_records
    
    # ═══════════════════════════════════════════════════════════════════════════
    # Product Generation
    # ═══════════════════════════════════════════════════════════════════════════
    
    def generate_product_name(self, category: str, manufacturer: str) -> str:
        """Generate a realistic building materials product name."""
        prefixes = ["Pro", "Premium", "Standard", "Economy", "Heavy-Duty", "Commercial"]
        
        if category == "PLUMBING":
            items = ["Copper Pipe", "PVC Fitting", "Ball Valve", "Gate Valve", "Check Valve",
                    "Brass Fitting", "Tee Connector", "Elbow", "Coupling", "Union"]
            sizes = ['1/2"', '3/4"', '1"', '1-1/4"', '1-1/2"', '2"', '3"', '4"']
        elif category == "HVAC":
            items = ["Air Filter", "Thermostat", "Duct Connector", "Vent Cover", "Damper",
                    "Refrigerant Line", "Condensate Pump", "Blower Motor", "Coil"]
            sizes = ["Small", "Medium", "Large", "XL", "Commercial"]
        elif category == "ELECTRICAL":
            items = ["Wire", "Conduit", "Junction Box", "Circuit Breaker", "Outlet",
                    "Switch", "Panel", "Connector", "Raceway", "Wire Nut"]
            sizes = ["12 AWG", "14 AWG", "10 AWG", "8 AWG", "6 AWG"]
        else:  # BUILDING_MATERIALS
            items = ["Lumber", "Plywood", "Drywall", "Insulation", "Shingle",
                    "Siding Panel", "OSB Board", "Trim", "Molding", "Flashing"]
            sizes = ['4x8', '4x10', '2x4x8', '2x6x8', '2x4x10']
        
        return f"{random.choice(prefixes)} {random.choice(items)} {random.choice(sizes)}"
    
    def generate_product_base(self, count: int = 100000) -> List[Dict]:
        """
        Generate base product records.
        
        Args:
            count: Number of unique products to generate
            
        Returns:
            List of product dictionaries
        """
        products = []
        categories = list(self.PRODUCT_CATEGORIES.keys())
        
        for i in range(count):
            category = random.choice(categories)
            manufacturer = random.choice(self.MANUFACTURERS)
            
            product = {
                "base_id": str(uuid.uuid4()),
                "product_name": self.generate_product_name(category, manufacturer),
                "category_l1": category,
                "category_l2": random.choice(self.PRODUCT_CATEGORIES[category]["L2"]),
                "category_l3": random.choice(self.PRODUCT_CATEGORIES[category]["L3"]),
                "manufacturer": manufacturer,
                "mpn": f"{manufacturer[:3].upper()}-{random.randint(10000, 99999)}",
                "upc": str(random.randint(10000000000, 99999999999)),
                "unit_of_measure": random.choice(["EA", "BX", "CS", "FT", "LF"]),
                "list_price": round(random.uniform(5.0, 500.0), 2),
                "weight_lbs": round(random.uniform(0.1, 50.0), 2),
                "is_hazardous": random.random() < 0.05
            }
            products.append(product)
        
        self.generated_products = products
        return products
    
    def generate_supplier_records(
        self, 
        products: List[Dict], 
        supplier: str,
        include_rate: float = 0.4,
        variation_rate: float = 0.25
    ) -> List[Dict]:
        """
        Generate supplier product records.
        
        Args:
            products: Base product list
            supplier: Supplier code (FERGUSON, HDSUPPLY, etc.)
            include_rate: Percentage of products to include for this supplier
            variation_rate: Percentage of products with data variations
            
        Returns:
            List of supplier product records
        """
        supplier_records = []
        
        for product in products:
            if random.random() > include_rate:
                continue
            
            # Apply price variance
            price_variance = random.uniform(0.85, 1.15)
            
            record = {
                "SUPPLIER_PRODUCT_ID": f"{supplier[:3]}-{str(uuid.uuid4())[:8].upper()}",
                "SUPPLIER_CODE": supplier,
                "SUPPLIER_SKU": f"{supplier[:2]}{random.randint(100000, 999999)}",
                "PRODUCT_NAME": product["product_name"],
                "PRODUCT_DESCRIPTION": f"{product['product_name']} - Quality {product['category_l1'].lower()} supplies",
                "CATEGORY_L1": product["category_l1"],
                "CATEGORY_L2": product["category_l2"],
                "CATEGORY_L3": product["category_l3"],
                "MANUFACTURER_NAME": product["manufacturer"],
                "MANUFACTURER_PART_NUMBER": product["mpn"],
                "UPC_CODE": product["upc"],
                "UNIT_OF_MEASURE": product["unit_of_measure"],
                "LIST_PRICE": round(product["list_price"] * price_variance, 2),
                "CURRENCY_CODE": "USD",
                "BRAND": product["manufacturer"],
                "WEIGHT_LBS": product["weight_lbs"],
                "IS_HAZARDOUS": product["is_hazardous"],
                "INVENTORY_STATUS": random.choice(["IN_STOCK", "LOW_STOCK", "OUT_OF_STOCK"]),
                "LAST_UPDATED": datetime.now().isoformat(),
                "_BASE_ID": product["base_id"],
                "_SOURCE_SYSTEM": supplier,
                "_SOURCE_ID": product["base_id"],
                "_LOADED_AT": datetime.now().isoformat(),
                "_IS_CURRENT": True,
                "_VERSION": 1
            }
            
            # Apply variations
            if random.random() < variation_rate:
                # Vary product name
                name_variations = [
                    lambda n: n.upper(),
                    lambda n: n.replace("-", " "),
                    lambda n: n.replace("Pro ", "Professional "),
                    lambda n: n + " " + random.choice(["(Pack)", "(Each)", "(Box)"])
                ]
                record["PRODUCT_NAME"] = random.choice(name_variations)(record["PRODUCT_NAME"])
                
                # Sometimes vary manufacturer name
                if random.random() < 0.2:
                    record["MANUFACTURER_NAME"] = record["MANUFACTURER_NAME"].upper()
            
            # Calculate row hash
            record["_ROW_HASH"] = hashlib.sha256(
                json.dumps({k: v for k, v in record.items() if not k.startswith("_")}, 
                          sort_keys=True, default=str).encode()
            ).hexdigest()
            
            supplier_records.append(record)
        
        return supplier_records
    
    # ═══════════════════════════════════════════════════════════════════════════
    # Snowflake Integration
    # ═══════════════════════════════════════════════════════════════════════════
    
    def load_to_snowflake(
        self, 
        session: 'Session', 
        records: List[Dict], 
        target_table: str
    ) -> int:
        """
        Load generated records to Snowflake table.
        
        Args:
            session: Snowpark Session
            records: List of record dictionaries
            target_table: Fully qualified table name
            
        Returns:
            Number of records loaded
        """
        if not SNOWPARK_AVAILABLE:
            raise ImportError("Snowpark is required for Snowflake integration")
        
        df = session.create_dataframe(records)
        df.write.mode("append").save_as_table(target_table)
        
        return len(records)


def generate_demo_data(
    customer_count: int = 12000,
    product_count: int = 100000,
    seed: int = 42
) -> Dict[str, List[Dict]]:
    """
    Generate complete demo dataset.
    
    Args:
        customer_count: Number of base customers
        product_count: Number of base products
        seed: Random seed for reproducibility
        
    Returns:
        Dictionary containing all generated datasets
    """
    generator = SyntheticDataGenerator(seed=seed)
    
    # Generate customers
    print(f"Generating {customer_count} base customers...")
    customers = generator.generate_customer_base(customer_count)
    
    print("Creating Salesforce records...")
    sf_records = generator.generate_salesforce_records(customers)
    
    print("Creating Oracle records...")
    oracle_records = generator.generate_oracle_records(customers)
    
    # Generate products
    print(f"Generating {product_count} base products...")
    products = generator.generate_product_base(product_count)
    
    print("Creating supplier records...")
    supplier_records = {}
    for supplier in generator.SUPPLIERS:
        supplier_records[supplier] = generator.generate_supplier_records(products, supplier)
        print(f"  {supplier}: {len(supplier_records[supplier])} products")
    
    # Calculate statistics
    sf_base_ids = {r["_BASE_ID"] for r in sf_records}
    oracle_base_ids = {r["_BASE_ID"] for r in oracle_records}
    overlap = sf_base_ids & oracle_base_ids
    
    print("\n" + "="*60)
    print("GENERATION COMPLETE")
    print("="*60)
    print(f"Base Customers: {len(customers)}")
    print(f"Salesforce Records: {len(sf_records)}")
    print(f"Oracle Records: {len(oracle_records)}")
    print(f"Cross-System Overlap: {len(overlap)} ({len(overlap)/len(customers)*100:.1f}%)")
    print(f"Base Products: {len(products)}")
    for supplier, records in supplier_records.items():
        print(f"{supplier} Products: {len(records)}")
    
    return {
        "base_customers": customers,
        "salesforce_accounts": sf_records,
        "oracle_customers": oracle_records,
        "base_products": products,
        "supplier_products": supplier_records
    }


if __name__ == "__main__":
    # Run demo generation
    data = generate_demo_data()
    
    # Sample output
    print("\n" + "="*60)
    print("SAMPLE SALESFORCE RECORD:")
    print("="*60)
    print(json.dumps(data["salesforce_accounts"][0], indent=2, default=str))
    
    print("\n" + "="*60)
    print("SAMPLE ORACLE RECORD:")
    print("="*60)
    print(json.dumps(data["oracle_customers"][0], indent=2, default=str))
