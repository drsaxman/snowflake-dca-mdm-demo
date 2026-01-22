#!/usr/bin/env python3
# ═══════════════════════════════════════════════════════════════════════════════
# MDM Matching Engine
# ═══════════════════════════════════════════════════════════════════════════════
# Implements fuzzy matching algorithms and AI-based entity resolution
# for customer and product MDM.
# ═══════════════════════════════════════════════════════════════════════════════

import re
import hashlib
import uuid
from typing import List, Dict, Any, Tuple, Optional, Set
from dataclasses import dataclass, field
from collections import defaultdict
from difflib import SequenceMatcher
import json

# Try to import optional dependencies
try:
    from snowflake.snowpark import Session
    from snowflake.snowpark.functions import col, lit, udf
    from snowflake.snowpark.types import StringType, FloatType
    SNOWPARK_AVAILABLE = True
except ImportError:
    SNOWPARK_AVAILABLE = False


@dataclass
class MatchCandidate:
    """Represents a potential match between two records."""
    record1_id: str
    record2_id: str
    record1_source: str
    record2_source: str
    match_score: float
    match_method: str
    match_attributes: Dict[str, float] = field(default_factory=dict)
    review_status: str = "PENDING"


@dataclass
class MatchGroup:
    """Represents a group of matched records."""
    group_id: str
    member_ids: List[str]
    member_sources: List[str]
    confidence: float
    match_method: str
    golden_candidate: Optional[Dict] = None


class MDMMatcher:
    """
    MDM Matching Engine for customer and product entity resolution.
    
    Implements:
    - Fuzzy string matching (Jaro-Winkler, Levenshtein)
    - Phonetic matching (Soundex, Metaphone)
    - Blocking strategies for scalability
    - ML-based scoring
    - AI-assisted complex matching
    """
    
    # ═══════════════════════════════════════════════════════════════════════════
    # Configuration
    # ═══════════════════════════════════════════════════════════════════════════
    
    # Thresholds for different match levels
    EXACT_MATCH_THRESHOLD = 0.99
    HIGH_CONFIDENCE_THRESHOLD = 0.85
    MEDIUM_CONFIDENCE_THRESHOLD = 0.70
    LOW_CONFIDENCE_THRESHOLD = 0.55
    
    # Auto-merge threshold
    AUTO_MERGE_THRESHOLD = 0.90
    
    # Field weights for customer matching
    CUSTOMER_FIELD_WEIGHTS = {
        "company_name": 0.35,
        "address": 0.20,
        "phone": 0.15,
        "email": 0.15,
        "city_state": 0.10,
        "postal_code": 0.05
    }
    
    # Field weights for product matching
    PRODUCT_FIELD_WEIGHTS = {
        "product_name": 0.30,
        "manufacturer": 0.20,
        "mpn": 0.20,
        "upc": 0.20,
        "category": 0.10
    }
    
    def __init__(self, session: Optional['Session'] = None):
        """Initialize the matcher with optional Snowflake session."""
        self.session = session
        self.match_candidates: List[MatchCandidate] = []
        self.match_groups: List[MatchGroup] = []
    
    # ═══════════════════════════════════════════════════════════════════════════
    # String Similarity Functions
    # ═══════════════════════════════════════════════════════════════════════════
    
    @staticmethod
    def normalize_string(s: str) -> str:
        """Normalize string for comparison."""
        if not s:
            return ""
        
        # Convert to lowercase
        s = s.lower().strip()
        
        # Remove common suffixes
        suffixes = [
            " inc", " inc.", " incorporated", " corp", " corp.", " corporation",
            " llc", " l.l.c.", " ltd", " ltd.", " limited", " co", " co.",
            " company", " industries", " enterprises", " group"
        ]
        for suffix in suffixes:
            if s.endswith(suffix):
                s = s[:-len(suffix)]
        
        # Remove special characters but keep spaces
        s = re.sub(r'[^\w\s]', '', s)
        
        # Normalize whitespace
        s = ' '.join(s.split())
        
        return s
    
    @staticmethod
    def normalize_phone(phone: str) -> str:
        """Normalize phone number to digits only."""
        if not phone:
            return ""
        return re.sub(r'\D', '', phone)[-10:]  # Last 10 digits
    
    @staticmethod
    def normalize_email(email: str) -> str:
        """Normalize email address."""
        if not email:
            return ""
        return email.lower().strip()
    
    @staticmethod
    def jaro_winkler_similarity(s1: str, s2: str) -> float:
        """
        Calculate Jaro-Winkler similarity between two strings.
        Returns a score between 0 and 1.
        """
        if not s1 or not s2:
            return 0.0
        
        if s1 == s2:
            return 1.0
        
        len1, len2 = len(s1), len(s2)
        match_distance = max(len1, len2) // 2 - 1
        
        s1_matches = [False] * len1
        s2_matches = [False] * len2
        
        matches = 0
        transpositions = 0
        
        # Find matches
        for i in range(len1):
            start = max(0, i - match_distance)
            end = min(i + match_distance + 1, len2)
            
            for j in range(start, end):
                if s2_matches[j] or s1[i] != s2[j]:
                    continue
                s1_matches[i] = True
                s2_matches[j] = True
                matches += 1
                break
        
        if matches == 0:
            return 0.0
        
        # Count transpositions
        k = 0
        for i in range(len1):
            if not s1_matches[i]:
                continue
            while not s2_matches[k]:
                k += 1
            if s1[i] != s2[k]:
                transpositions += 1
            k += 1
        
        jaro = (matches / len1 + matches / len2 + 
                (matches - transpositions / 2) / matches) / 3
        
        # Winkler modification
        prefix = 0
        for i in range(min(len1, len2, 4)):
            if s1[i] == s2[i]:
                prefix += 1
            else:
                break
        
        return jaro + 0.1 * prefix * (1 - jaro)
    
    @staticmethod
    def levenshtein_similarity(s1: str, s2: str) -> float:
        """
        Calculate normalized Levenshtein similarity.
        Returns a score between 0 and 1.
        """
        if not s1 or not s2:
            return 0.0
        
        if s1 == s2:
            return 1.0
        
        len1, len2 = len(s1), len(s2)
        
        # Create distance matrix
        dp = [[0] * (len2 + 1) for _ in range(len1 + 1)]
        
        for i in range(len1 + 1):
            dp[i][0] = i
        for j in range(len2 + 1):
            dp[0][j] = j
        
        for i in range(1, len1 + 1):
            for j in range(1, len2 + 1):
                cost = 0 if s1[i-1] == s2[j-1] else 1
                dp[i][j] = min(
                    dp[i-1][j] + 1,      # Deletion
                    dp[i][j-1] + 1,      # Insertion
                    dp[i-1][j-1] + cost  # Substitution
                )
        
        distance = dp[len1][len2]
        max_len = max(len1, len2)
        
        return 1 - (distance / max_len)
    
    @staticmethod
    def soundex(s: str) -> str:
        """Generate Soundex code for a string."""
        if not s:
            return ""
        
        s = s.upper()
        s = ''.join(c for c in s if c.isalpha())
        
        if not s:
            return ""
        
        # Keep first letter
        soundex = s[0]
        
        # Mapping
        mapping = {
            'B': '1', 'F': '1', 'P': '1', 'V': '1',
            'C': '2', 'G': '2', 'J': '2', 'K': '2', 'Q': '2', 'S': '2', 'X': '2', 'Z': '2',
            'D': '3', 'T': '3',
            'L': '4',
            'M': '5', 'N': '5',
            'R': '6'
        }
        
        prev_code = mapping.get(s[0], '0')
        
        for char in s[1:]:
            code = mapping.get(char, '0')
            if code != '0' and code != prev_code:
                soundex += code
            prev_code = code
            if len(soundex) == 4:
                break
        
        soundex = soundex.ljust(4, '0')
        return soundex[:4]
    
    def calculate_string_similarity(self, s1: str, s2: str) -> float:
        """Calculate combined string similarity using multiple algorithms."""
        if not s1 or not s2:
            return 0.0
        
        # Normalize strings
        n1 = self.normalize_string(s1)
        n2 = self.normalize_string(s2)
        
        if n1 == n2:
            return 1.0
        
        # Calculate different similarity scores
        jaro = self.jaro_winkler_similarity(n1, n2)
        lev = self.levenshtein_similarity(n1, n2)
        
        # Soundex bonus for phonetic similarity
        soundex_bonus = 0.05 if self.soundex(n1) == self.soundex(n2) else 0.0
        
        # Token-based similarity for multi-word strings
        tokens1 = set(n1.split())
        tokens2 = set(n2.split())
        if tokens1 and tokens2:
            jaccard = len(tokens1 & tokens2) / len(tokens1 | tokens2)
        else:
            jaccard = 0.0
        
        # Weighted combination
        combined = (jaro * 0.4) + (lev * 0.3) + (jaccard * 0.3) + soundex_bonus
        
        return min(combined, 1.0)
    
    # ═══════════════════════════════════════════════════════════════════════════
    # Customer Matching
    # ═══════════════════════════════════════════════════════════════════════════
    
    def match_customer_records(
        self,
        record1: Dict[str, Any],
        record2: Dict[str, Any]
    ) -> MatchCandidate:
        """
        Calculate match score between two customer records.
        
        Args:
            record1: First customer record
            record2: Second customer record
            
        Returns:
            MatchCandidate with score and details
        """
        scores = {}
        
        # Company name similarity
        name1 = record1.get("ACCOUNT_NAME") or record1.get("CUSTOMER_NAME", "")
        name2 = record2.get("ACCOUNT_NAME") or record2.get("CUSTOMER_NAME", "")
        scores["company_name"] = self.calculate_string_similarity(name1, name2)
        
        # Address similarity
        addr1 = record1.get("BILLING_STREET") or record1.get("ADDRESS_LINE1", "")
        addr2 = record2.get("BILLING_STREET") or record2.get("ADDRESS_LINE1", "")
        scores["address"] = self.calculate_string_similarity(addr1, addr2)
        
        # Phone similarity
        phone1 = record1.get("PHONE") or record1.get("PHONE_NUMBER", "")
        phone2 = record2.get("PHONE") or record2.get("PHONE_NUMBER", "")
        norm_phone1 = self.normalize_phone(phone1)
        norm_phone2 = self.normalize_phone(phone2)
        scores["phone"] = 1.0 if norm_phone1 and norm_phone1 == norm_phone2 else 0.0
        
        # Email similarity
        email1 = record1.get("EMAIL") or record1.get("EMAIL_ADDRESS", "")
        email2 = record2.get("EMAIL") or record2.get("EMAIL_ADDRESS", "")
        norm_email1 = self.normalize_email(email1)
        norm_email2 = self.normalize_email(email2)
        if norm_email1 and norm_email2:
            # Compare domains
            domain1 = norm_email1.split("@")[-1] if "@" in norm_email1 else ""
            domain2 = norm_email2.split("@")[-1] if "@" in norm_email2 else ""
            scores["email"] = 1.0 if domain1 == domain2 else 0.5
        else:
            scores["email"] = 0.0
        
        # City/State similarity
        city_state1 = f"{record1.get('BILLING_CITY', '')} {record1.get('BILLING_STATE', '')}".strip()
        city_state2 = f"{record2.get('CITY', '')} {record2.get('STATE_PROVINCE', '')}".strip()
        scores["city_state"] = self.calculate_string_similarity(city_state1, city_state2)
        
        # Postal code
        postal1 = record1.get("BILLING_POSTAL_CODE") or record1.get("POSTAL_CODE", "")
        postal2 = record2.get("BILLING_POSTAL_CODE") or record2.get("POSTAL_CODE", "")
        scores["postal_code"] = 1.0 if postal1 and postal1 == postal2 else 0.0
        
        # Calculate weighted score
        total_score = sum(
            scores[field] * weight 
            for field, weight in self.CUSTOMER_FIELD_WEIGHTS.items()
        )
        
        # Determine match method
        if total_score >= self.EXACT_MATCH_THRESHOLD:
            method = "EXACT"
        elif total_score >= self.HIGH_CONFIDENCE_THRESHOLD:
            method = "FUZZY_HIGH"
        elif total_score >= self.MEDIUM_CONFIDENCE_THRESHOLD:
            method = "FUZZY_MEDIUM"
        else:
            method = "FUZZY_LOW"
        
        # Determine review status
        if total_score >= self.AUTO_MERGE_THRESHOLD:
            status = "AUTO_MERGED"
        elif total_score >= self.LOW_CONFIDENCE_THRESHOLD:
            status = "PENDING_REVIEW"
        else:
            status = "NO_MATCH"
        
        return MatchCandidate(
            record1_id=record1.get("_SOURCE_ID", record1.get("ACCOUNT_ID", str(uuid.uuid4()))),
            record2_id=record2.get("_SOURCE_ID", record2.get("ORACLE_CUSTOMER_ID", str(uuid.uuid4()))),
            record1_source=record1.get("_SOURCE_SYSTEM", "UNKNOWN"),
            record2_source=record2.get("_SOURCE_SYSTEM", "UNKNOWN"),
            match_score=round(total_score, 4),
            match_method=method,
            match_attributes=scores,
            review_status=status
        )
    
    # ═══════════════════════════════════════════════════════════════════════════
    # Product Matching
    # ═══════════════════════════════════════════════════════════════════════════
    
    def match_product_records(
        self,
        record1: Dict[str, Any],
        record2: Dict[str, Any]
    ) -> MatchCandidate:
        """
        Calculate match score between two product records.
        
        Args:
            record1: First product record
            record2: Second product record
            
        Returns:
            MatchCandidate with score and details
        """
        scores = {}
        
        # Check for exact identifier matches first
        upc1 = record1.get("UPC_CODE", "")
        upc2 = record2.get("UPC_CODE", "")
        if upc1 and upc1 == upc2:
            return MatchCandidate(
                record1_id=record1.get("SUPPLIER_PRODUCT_ID", str(uuid.uuid4())),
                record2_id=record2.get("SUPPLIER_PRODUCT_ID", str(uuid.uuid4())),
                record1_source=record1.get("SUPPLIER_CODE", "UNKNOWN"),
                record2_source=record2.get("SUPPLIER_CODE", "UNKNOWN"),
                match_score=1.0,
                match_method="UPC_EXACT",
                match_attributes={"upc": 1.0},
                review_status="AUTO_MERGED"
            )
        
        mpn1 = record1.get("MANUFACTURER_PART_NUMBER", "")
        mpn2 = record2.get("MANUFACTURER_PART_NUMBER", "")
        mfg1 = self.normalize_string(record1.get("MANUFACTURER_NAME", ""))
        mfg2 = self.normalize_string(record2.get("MANUFACTURER_NAME", ""))
        if mpn1 and mpn1 == mpn2 and mfg1 == mfg2:
            return MatchCandidate(
                record1_id=record1.get("SUPPLIER_PRODUCT_ID", str(uuid.uuid4())),
                record2_id=record2.get("SUPPLIER_PRODUCT_ID", str(uuid.uuid4())),
                record1_source=record1.get("SUPPLIER_CODE", "UNKNOWN"),
                record2_source=record2.get("SUPPLIER_CODE", "UNKNOWN"),
                match_score=0.98,
                match_method="MPN_EXACT",
                match_attributes={"mpn": 1.0, "manufacturer": 1.0},
                review_status="AUTO_MERGED"
            )
        
        # Fuzzy matching for product name
        name1 = record1.get("PRODUCT_NAME", "")
        name2 = record2.get("PRODUCT_NAME", "")
        scores["product_name"] = self.calculate_string_similarity(name1, name2)
        
        # Manufacturer similarity
        scores["manufacturer"] = self.calculate_string_similarity(
            record1.get("MANUFACTURER_NAME", ""),
            record2.get("MANUFACTURER_NAME", "")
        )
        
        # MPN similarity (partial match)
        if mpn1 and mpn2:
            scores["mpn"] = self.levenshtein_similarity(mpn1.upper(), mpn2.upper())
        else:
            scores["mpn"] = 0.0
        
        # UPC similarity
        if upc1 and upc2:
            scores["upc"] = 1.0 if upc1 == upc2 else 0.0
        else:
            scores["upc"] = 0.0
        
        # Category similarity
        cat1 = f"{record1.get('CATEGORY_L1', '')} {record1.get('CATEGORY_L2', '')}"
        cat2 = f"{record2.get('CATEGORY_L1', '')} {record2.get('CATEGORY_L2', '')}"
        scores["category"] = self.calculate_string_similarity(cat1, cat2)
        
        # Calculate weighted score
        total_score = sum(
            scores[field] * weight 
            for field, weight in self.PRODUCT_FIELD_WEIGHTS.items()
        )
        
        # Determine match method and status
        if total_score >= self.HIGH_CONFIDENCE_THRESHOLD:
            method = "FUZZY_NAME"
            status = "PENDING_REVIEW"  # Products need more careful review
        elif total_score >= self.MEDIUM_CONFIDENCE_THRESHOLD:
            method = "FUZZY_NAME"
            status = "PENDING_REVIEW"
        else:
            method = "FUZZY_LOW"
            status = "NEEDS_INVESTIGATION"
        
        return MatchCandidate(
            record1_id=record1.get("SUPPLIER_PRODUCT_ID", str(uuid.uuid4())),
            record2_id=record2.get("SUPPLIER_PRODUCT_ID", str(uuid.uuid4())),
            record1_source=record1.get("SUPPLIER_CODE", "UNKNOWN"),
            record2_source=record2.get("SUPPLIER_CODE", "UNKNOWN"),
            match_score=round(total_score, 4),
            match_method=method,
            match_attributes=scores,
            review_status=status
        )
    
    # ═══════════════════════════════════════════════════════════════════════════
    # Blocking Strategies
    # ═══════════════════════════════════════════════════════════════════════════
    
    def generate_customer_blocks(
        self, 
        records: List[Dict]
    ) -> Dict[str, List[Dict]]:
        """
        Generate blocking keys for customers to reduce comparison space.
        
        Uses multiple blocking keys:
        - First 3 chars of company name + state
        - Soundex of company name + postal prefix
        - Phone area code
        """
        blocks = defaultdict(list)
        
        for record in records:
            # Get company name
            name = record.get("ACCOUNT_NAME") or record.get("CUSTOMER_NAME", "")
            name_normalized = self.normalize_string(name)
            
            # Get location info
            state = record.get("BILLING_STATE") or record.get("STATE_PROVINCE", "")
            postal = record.get("BILLING_POSTAL_CODE") or record.get("POSTAL_CODE", "")
            phone = record.get("PHONE") or record.get("PHONE_NUMBER", "")
            
            # Block 1: Name prefix + state
            if name_normalized and state:
                key1 = f"NS:{name_normalized[:3]}:{state}"
                blocks[key1].append(record)
            
            # Block 2: Soundex + postal prefix
            if name_normalized and postal:
                soundex = self.soundex(name_normalized.split()[0] if name_normalized else "")
                key2 = f"SP:{soundex}:{postal[:3]}"
                blocks[key2].append(record)
            
            # Block 3: Phone area code
            phone_digits = self.normalize_phone(phone)
            if len(phone_digits) >= 3:
                key3 = f"PH:{phone_digits[:3]}"
                blocks[key3].append(record)
        
        return dict(blocks)
    
    def generate_product_blocks(
        self, 
        records: List[Dict]
    ) -> Dict[str, List[Dict]]:
        """
        Generate blocking keys for products.
        
        Uses:
        - Category + manufacturer prefix
        - UPC prefix
        - MPN prefix + manufacturer
        """
        blocks = defaultdict(list)
        
        for record in records:
            category = record.get("CATEGORY_L1", "")
            manufacturer = self.normalize_string(record.get("MANUFACTURER_NAME", ""))
            upc = record.get("UPC_CODE", "")
            mpn = record.get("MANUFACTURER_PART_NUMBER", "")
            
            # Block 1: Category + manufacturer prefix
            if category and manufacturer:
                key1 = f"CM:{category}:{manufacturer[:3]}"
                blocks[key1].append(record)
            
            # Block 2: UPC prefix
            if upc and len(upc) >= 6:
                key2 = f"UPC:{upc[:6]}"
                blocks[key2].append(record)
            
            # Block 3: MPN prefix + manufacturer
            if mpn and manufacturer:
                key3 = f"MPN:{mpn[:5]}:{manufacturer[:3]}"
                blocks[key3].append(record)
        
        return dict(blocks)
    
    # ═══════════════════════════════════════════════════════════════════════════
    # Match Group Formation
    # ═══════════════════════════════════════════════════════════════════════════
    
    def form_match_groups(
        self,
        candidates: List[MatchCandidate],
        threshold: float = 0.55
    ) -> List[MatchGroup]:
        """
        Form match groups from match candidates using Union-Find.
        
        Args:
            candidates: List of match candidates
            threshold: Minimum score to form a group
            
        Returns:
            List of MatchGroup objects
        """
        # Filter candidates by threshold
        valid_candidates = [c for c in candidates if c.match_score >= threshold]
        
        # Build Union-Find structure
        parent = {}
        rank = {}
        source_map = {}  # Track source systems for each record
        
        def find(x):
            if x not in parent:
                parent[x] = x
                rank[x] = 0
            if parent[x] != x:
                parent[x] = find(parent[x])
            return parent[x]
        
        def union(x, y):
            px, py = find(x), find(y)
            if px == py:
                return
            if rank[px] < rank[py]:
                px, py = py, px
            parent[py] = px
            if rank[px] == rank[py]:
                rank[px] += 1
        
        # Process candidates
        for candidate in valid_candidates:
            union(candidate.record1_id, candidate.record2_id)
            source_map[candidate.record1_id] = candidate.record1_source
            source_map[candidate.record2_id] = candidate.record2_source
        
        # Collect groups
        groups_dict = defaultdict(list)
        for record_id in parent:
            root = find(record_id)
            groups_dict[root].append(record_id)
        
        # Calculate group confidence
        match_groups = []
        for root, members in groups_dict.items():
            if len(members) < 2:
                continue
            
            # Find best score for this group
            group_scores = [
                c.match_score for c in valid_candidates
                if c.record1_id in members or c.record2_id in members
            ]
            avg_confidence = sum(group_scores) / len(group_scores) if group_scores else 0.0
            
            # Determine method
            methods = [
                c.match_method for c in valid_candidates
                if c.record1_id in members or c.record2_id in members
            ]
            if "EXACT" in methods or "UPC_EXACT" in methods or "MPN_EXACT" in methods:
                primary_method = methods[0]
            else:
                primary_method = "FUZZY_HIGH" if avg_confidence >= 0.85 else "FUZZY_MEDIUM"
            
            match_groups.append(MatchGroup(
                group_id=str(uuid.uuid4()),
                member_ids=members,
                member_sources=[source_map.get(m, "UNKNOWN") for m in members],
                confidence=round(avg_confidence, 4),
                match_method=primary_method
            ))
        
        return match_groups
    
    # ═══════════════════════════════════════════════════════════════════════════
    # Golden Record Creation
    # ═══════════════════════════════════════════════════════════════════════════
    
    def create_customer_golden_record(
        self,
        source_records: List[Dict],
        match_group: MatchGroup
    ) -> Dict[str, Any]:
        """
        Create a golden customer record from matched source records.
        
        Uses survivorship rules:
        - Most recent wins for transactional data
        - Most complete wins for descriptive data
        - Highest trust source wins for conflicts
        """
        # Source trust ranking
        SOURCE_TRUST = {
            "SALESFORCE": 2,
            "ORACLE_ERP": 1
        }
        
        # Sort by trust level
        sorted_records = sorted(
            source_records,
            key=lambda r: SOURCE_TRUST.get(r.get("_SOURCE_SYSTEM", ""), 0),
            reverse=True
        )
        
        # Start with highest trust record
        golden = {
            "GOLDEN_ID": str(uuid.uuid4()),
            "MATCH_GROUP_ID": match_group.group_id,
            "MATCH_CONFIDENCE": match_group.confidence,
            "MATCH_METHOD": match_group.match_method,
            "SOURCE_SYSTEMS": list(set(match_group.member_sources)),
            "SOURCE_RECORD_COUNT": len(source_records)
        }
        
        # Collect values for each field
        def get_best_value(field_mappings: List[Tuple[str, str]]) -> Optional[str]:
            """Get best non-null value from field mappings."""
            for record in sorted_records:
                for field, _ in field_mappings:
                    value = record.get(field)
                    if value and str(value).strip():
                        return value
            return None
        
        # Map fields with survivorship
        golden["COMPANY_NAME"] = get_best_value([
            ("ACCOUNT_NAME", "SALESFORCE"),
            ("CUSTOMER_NAME", "ORACLE")
        ])
        
        golden["BILLING_STREET"] = get_best_value([
            ("BILLING_STREET", "SALESFORCE"),
            ("ADDRESS_LINE1", "ORACLE")
        ])
        
        golden["BILLING_CITY"] = get_best_value([
            ("BILLING_CITY", "SALESFORCE"),
            ("CITY", "ORACLE")
        ])
        
        golden["BILLING_STATE"] = get_best_value([
            ("BILLING_STATE", "SALESFORCE"),
            ("STATE_PROVINCE", "ORACLE")
        ])
        
        golden["BILLING_POSTAL_CODE"] = get_best_value([
            ("BILLING_POSTAL_CODE", "SALESFORCE"),
            ("POSTAL_CODE", "ORACLE")
        ])
        
        golden["PHONE"] = get_best_value([
            ("PHONE", "SALESFORCE"),
            ("PHONE_NUMBER", "ORACLE")
        ])
        
        golden["EMAIL"] = get_best_value([
            ("EMAIL", "SALESFORCE"),
            ("EMAIL_ADDRESS", "ORACLE")
        ])
        
        # Collect source IDs
        golden["SALESFORCE_ACCOUNT_IDS"] = [
            r.get("ACCOUNT_ID") for r in source_records
            if r.get("_SOURCE_SYSTEM") == "SALESFORCE"
        ]
        golden["ORACLE_CUSTOMER_IDS"] = [
            r.get("ORACLE_CUSTOMER_ID") for r in source_records
            if r.get("_SOURCE_SYSTEM") == "ORACLE_ERP"
        ]
        
        # Calculate data quality score
        fields_to_check = [
            "COMPANY_NAME", "BILLING_STREET", "BILLING_CITY", "BILLING_STATE",
            "BILLING_POSTAL_CODE", "PHONE", "EMAIL"
        ]
        filled = sum(1 for f in fields_to_check if golden.get(f))
        golden["DATA_QUALITY_SCORE"] = round((filled / len(fields_to_check)) * 100)
        golden["COMPLETENESS_SCORE"] = golden["DATA_QUALITY_SCORE"]
        
        # Review status based on confidence
        if match_group.confidence >= self.AUTO_MERGE_THRESHOLD:
            golden["REVIEW_STATUS"] = "AUTO_MERGED"
        else:
            golden["REVIEW_STATUS"] = "PENDING_REVIEW"
        
        return golden


def run_customer_matching(
    salesforce_records: List[Dict],
    oracle_records: List[Dict],
    threshold: float = 0.55
) -> Tuple[List[MatchCandidate], List[MatchGroup]]:
    """
    Run the complete customer matching process.
    
    Args:
        salesforce_records: List of Salesforce account records
        oracle_records: List of Oracle customer records
        threshold: Minimum match score threshold
        
    Returns:
        Tuple of (match_candidates, match_groups)
    """
    matcher = MDMMatcher()
    
    print(f"Processing {len(salesforce_records)} Salesforce + {len(oracle_records)} Oracle records...")
    
    # Combine records
    all_records = salesforce_records + oracle_records
    
    # Generate blocks
    print("Generating blocking keys...")
    blocks = matcher.generate_customer_blocks(all_records)
    print(f"Created {len(blocks)} blocks")
    
    # Find candidates within blocks
    print("Finding match candidates...")
    candidates = []
    comparisons = 0
    
    for block_key, block_records in blocks.items():
        if len(block_records) < 2:
            continue
        
        # Compare within block
        for i in range(len(block_records)):
            for j in range(i + 1, len(block_records)):
                r1, r2 = block_records[i], block_records[j]
                
                # Skip same-source comparisons
                if r1.get("_SOURCE_SYSTEM") == r2.get("_SOURCE_SYSTEM"):
                    continue
                
                comparisons += 1
                candidate = matcher.match_customer_records(r1, r2)
                
                if candidate.match_score >= threshold:
                    candidates.append(candidate)
    
    print(f"Made {comparisons} comparisons, found {len(candidates)} candidates")
    
    # Form groups
    print("Forming match groups...")
    groups = matcher.form_match_groups(candidates, threshold)
    print(f"Formed {len(groups)} match groups")
    
    # Statistics
    auto_merged = sum(1 for c in candidates if c.review_status == "AUTO_MERGED")
    pending = sum(1 for c in candidates if c.review_status == "PENDING_REVIEW")
    
    print("\n" + "="*60)
    print("MATCHING COMPLETE")
    print("="*60)
    print(f"Total Candidates: {len(candidates)}")
    print(f"Auto-Merged: {auto_merged}")
    print(f"Pending Review: {pending}")
    print(f"Match Groups: {len(groups)}")
    
    return candidates, groups


if __name__ == "__main__":
    # Demo with sample data
    from synthetic_data_generator import generate_demo_data
    
    print("Generating demo data...")
    data = generate_demo_data(customer_count=1000, product_count=5000)
    
    print("\nRunning customer matching...")
    candidates, groups = run_customer_matching(
        data["salesforce_accounts"],
        data["oracle_customers"]
    )
    
    # Show sample matches
    print("\n" + "="*60)
    print("SAMPLE HIGH-CONFIDENCE MATCHES:")
    print("="*60)
    
    high_conf = [c for c in candidates if c.match_score >= 0.85][:5]
    for c in high_conf:
        print(f"\nScore: {c.match_score:.4f} ({c.match_method})")
        print(f"  {c.record1_source}: {c.record1_id}")
        print(f"  {c.record2_source}: {c.record2_id}")
        print(f"  Attributes: {c.match_attributes}")
