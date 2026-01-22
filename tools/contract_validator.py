#!/usr/bin/env python3
# ═══════════════════════════════════════════════════════════════════════════════
# Data Contract Validator for MDM Demo
# ═══════════════════════════════════════════════════════════════════════════════
# Validates data contracts and checks data quality against contract rules.
# ═══════════════════════════════════════════════════════════════════════════════

import yaml
import json
import re
from typing import List, Dict, Any, Optional, Tuple
from dataclasses import dataclass, field
from pathlib import Path
from datetime import datetime


@dataclass
class ValidationResult:
    """Result of a single validation check."""
    rule_id: str
    rule_name: str
    column: Optional[str]
    passed: bool
    severity: str
    message: str
    failed_count: int = 0
    total_count: int = 0
    threshold: float = 0


@dataclass
class ContractValidationReport:
    """Complete validation report for a contract."""
    contract_id: str
    contract_version: str
    validated_at: str
    table: str
    total_rules: int
    passed_rules: int
    failed_rules: int
    warning_rules: int
    results: List[ValidationResult] = field(default_factory=list)
    overall_status: str = "UNKNOWN"
    data_quality_score: float = 0.0


class ContractValidator:
    """
    Validates data contracts and checks data quality.
    
    Supports:
    - Schema validation
    - Not null checks
    - Unique checks
    - Regex pattern matching
    - Value range checks
    - Accepted values checks
    - Custom SQL rules
    - SLA monitoring
    """
    
    def __init__(self, contracts_path: str = "contracts"):
        """Initialize validator with path to contracts directory."""
        self.contracts_path = Path(contracts_path)
        self.contracts: Dict[str, Dict] = {}
        self.load_contracts()
    
    def load_contracts(self) -> None:
        """Load all contract YAML files."""
        if not self.contracts_path.exists():
            return
        
        for yaml_file in self.contracts_path.rglob("*.yml"):
            try:
                with open(yaml_file, 'r') as f:
                    contract = yaml.safe_load(f)
                    if contract and 'contract' in contract:
                        contract_id = contract['contract'].get('id')
                        if contract_id:
                            self.contracts[contract_id] = contract
            except Exception as e:
                print(f"Error loading {yaml_file}: {e}")
    
    def get_contract(self, contract_id: str) -> Optional[Dict]:
        """Get a contract by ID."""
        return self.contracts.get(contract_id)
    
    def validate_schema(
        self, 
        contract: Dict, 
        actual_columns: List[Dict[str, str]]
    ) -> List[ValidationResult]:
        """
        Validate that actual columns match contract schema.
        
        Args:
            contract: Contract dictionary
            actual_columns: List of {"name": str, "type": str} from actual table
            
        Returns:
            List of ValidationResult
        """
        results = []
        expected_columns = contract.get('columns', [])
        
        actual_map = {c['name'].upper(): c for c in actual_columns}
        
        for expected in expected_columns:
            col_name = expected['name'].upper()
            
            if col_name not in actual_map:
                results.append(ValidationResult(
                    rule_id="SCHEMA_001",
                    rule_name="column_exists",
                    column=expected['name'],
                    passed=False,
                    severity="CRITICAL",
                    message=f"Column {expected['name']} not found in table"
                ))
            else:
                actual = actual_map[col_name]
                # Check type compatibility (simplified)
                expected_type = expected['type'].upper().split('(')[0]
                actual_type = actual['type'].upper().split('(')[0]
                
                if expected_type != actual_type:
                    # Some type aliases
                    type_aliases = {
                        "VARCHAR": ["TEXT", "STRING"],
                        "NUMBER": ["DECIMAL", "NUMERIC", "INT", "INTEGER", "FLOAT"],
                        "TIMESTAMP_NTZ": ["TIMESTAMP", "DATETIME"],
                        "BOOLEAN": ["BOOL"]
                    }
                    
                    compatible = False
                    for base, aliases in type_aliases.items():
                        if expected_type == base and actual_type in aliases:
                            compatible = True
                            break
                        if actual_type == base and expected_type in aliases:
                            compatible = True
                            break
                    
                    if not compatible:
                        results.append(ValidationResult(
                            rule_id="SCHEMA_002",
                            rule_name="column_type_match",
                            column=expected['name'],
                            passed=False,
                            severity="ERROR",
                            message=f"Column {expected['name']} type mismatch: expected {expected['type']}, got {actual['type']}"
                        ))
                    else:
                        results.append(ValidationResult(
                            rule_id="SCHEMA_002",
                            rule_name="column_type_match",
                            column=expected['name'],
                            passed=True,
                            severity="INFO",
                            message=f"Column {expected['name']} type is compatible"
                        ))
                else:
                    results.append(ValidationResult(
                        rule_id="SCHEMA_002",
                        rule_name="column_type_match",
                        column=expected['name'],
                        passed=True,
                        severity="INFO",
                        message=f"Column {expected['name']} type matches"
                    ))
        
        return results
    
    def validate_quality_rule(
        self, 
        rule: Dict, 
        data: List[Dict]
    ) -> ValidationResult:
        """
        Validate a single quality rule against data.
        
        Args:
            rule: Quality rule definition
            data: List of record dictionaries
            
        Returns:
            ValidationResult
        """
        rule_id = rule.get('rule_id', 'UNKNOWN')
        rule_name = rule.get('name', 'unnamed_rule')
        rule_type = rule.get('type', 'custom')
        column = rule.get('column')
        severity = rule.get('severity', 'WARNING')
        threshold = rule.get('threshold', 0)
        allow_null = rule.get('allow_null', False)
        
        total_count = len(data)
        failed_count = 0
        
        if total_count == 0:
            return ValidationResult(
                rule_id=rule_id,
                rule_name=rule_name,
                column=column,
                passed=True,
                severity="INFO",
                message="No data to validate",
                total_count=0
            )
        
        if rule_type == 'not_null':
            for record in data:
                value = record.get(column)
                if value is None or (isinstance(value, str) and not value.strip()):
                    failed_count += 1
        
        elif rule_type == 'not_empty':
            for record in data:
                value = record.get(column)
                if not value or (isinstance(value, str) and not value.strip()):
                    failed_count += 1
        
        elif rule_type == 'unique':
            values = [record.get(column) for record in data]
            non_null_values = [v for v in values if v is not None]
            duplicates = len(non_null_values) - len(set(non_null_values))
            failed_count = duplicates
        
        elif rule_type == 'unique_combination':
            columns = rule.get('columns', [])
            combinations = []
            for record in data:
                combo = tuple(record.get(c) for c in columns)
                if None not in combo:
                    combinations.append(combo)
            duplicates = len(combinations) - len(set(combinations))
            failed_count = duplicates
        
        elif rule_type == 'regex':
            pattern = rule.get('pattern', '')
            try:
                regex = re.compile(pattern)
                for record in data:
                    value = record.get(column)
                    if value is None:
                        if not allow_null:
                            failed_count += 1
                    elif not regex.match(str(value)):
                        failed_count += 1
            except re.error:
                return ValidationResult(
                    rule_id=rule_id,
                    rule_name=rule_name,
                    column=column,
                    passed=False,
                    severity="ERROR",
                    message=f"Invalid regex pattern: {pattern}"
                )
        
        elif rule_type == 'range':
            min_val = rule.get('min_value')
            max_val = rule.get('max_value')
            for record in data:
                value = record.get(column)
                if value is None:
                    if not allow_null:
                        failed_count += 1
                else:
                    try:
                        num_val = float(value)
                        if min_val is not None and num_val < min_val:
                            failed_count += 1
                        elif max_val is not None and num_val > max_val:
                            failed_count += 1
                    except (ValueError, TypeError):
                        failed_count += 1
        
        elif rule_type == 'accepted_values':
            accepted = rule.get('values', [])
            for record in data:
                value = record.get(column)
                if value is None:
                    if not allow_null:
                        failed_count += 1
                elif value not in accepted:
                    failed_count += 1
        
        # Check threshold
        passed = failed_count <= threshold
        
        if passed:
            message = f"Rule passed: {failed_count} failures (threshold: {threshold})"
        else:
            message = f"Rule failed: {failed_count} failures exceeds threshold of {threshold}"
        
        return ValidationResult(
            rule_id=rule_id,
            rule_name=rule_name,
            column=column,
            passed=passed,
            severity=severity,
            message=message,
            failed_count=failed_count,
            total_count=total_count,
            threshold=threshold
        )
    
    def validate_contract(
        self, 
        contract_id: str, 
        data: List[Dict],
        actual_columns: Optional[List[Dict[str, str]]] = None
    ) -> ContractValidationReport:
        """
        Validate data against a contract.
        
        Args:
            contract_id: Contract ID to validate against
            data: List of record dictionaries
            actual_columns: Optional list of actual table columns
            
        Returns:
            ContractValidationReport
        """
        contract = self.get_contract(contract_id)
        if not contract:
            return ContractValidationReport(
                contract_id=contract_id,
                contract_version="UNKNOWN",
                validated_at=datetime.now().isoformat(),
                table="UNKNOWN",
                total_rules=0,
                passed_rules=0,
                failed_rules=1,
                warning_rules=0,
                results=[ValidationResult(
                    rule_id="CONTRACT_001",
                    rule_name="contract_exists",
                    column=None,
                    passed=False,
                    severity="CRITICAL",
                    message=f"Contract {contract_id} not found"
                )],
                overall_status="FAILED"
            )
        
        contract_meta = contract.get('contract', {})
        schema_info = contract.get('schema', {})
        quality_rules = contract.get('quality_rules', [])
        
        results = []
        
        # Validate schema if columns provided
        if actual_columns:
            schema_results = self.validate_schema(contract, actual_columns)
            results.extend(schema_results)
        
        # Validate quality rules
        for rule in quality_rules:
            result = self.validate_quality_rule(rule, data)
            results.append(result)
        
        # Calculate summary
        passed_rules = sum(1 for r in results if r.passed)
        failed_rules = sum(1 for r in results if not r.passed and r.severity == "CRITICAL")
        warning_rules = sum(1 for r in results if not r.passed and r.severity in ["WARNING", "ERROR"])
        
        # Determine overall status
        critical_failures = [r for r in results if not r.passed and r.severity == "CRITICAL"]
        if critical_failures:
            overall_status = "FAILED"
        elif warning_rules > 0:
            overall_status = "WARNING"
        else:
            overall_status = "PASSED"
        
        # Calculate quality score
        total_rules = len(results)
        quality_score = (passed_rules / total_rules * 100) if total_rules > 0 else 100.0
        
        return ContractValidationReport(
            contract_id=contract_id,
            contract_version=contract_meta.get('version', '1.0.0'),
            validated_at=datetime.now().isoformat(),
            table=f"{schema_info.get('database', '')}.{schema_info.get('schema', '')}.{schema_info.get('table', '')}",
            total_rules=total_rules,
            passed_rules=passed_rules,
            failed_rules=failed_rules,
            warning_rules=warning_rules,
            results=results,
            overall_status=overall_status,
            data_quality_score=round(quality_score, 2)
        )
    
    def validate_sla(
        self, 
        contract_id: str,
        last_load_time: datetime,
        record_count: int
    ) -> List[ValidationResult]:
        """
        Validate SLA requirements for a contract.
        
        Args:
            contract_id: Contract ID
            last_load_time: Timestamp of last data load
            record_count: Current record count
            
        Returns:
            List of ValidationResult
        """
        contract = self.get_contract(contract_id)
        if not contract:
            return []
        
        sla = contract.get('sla', {})
        results = []
        
        # Freshness check
        freshness = sla.get('freshness', {})
        max_age_hours = freshness.get('max_age_hours')
        if max_age_hours:
            age_hours = (datetime.now() - last_load_time).total_seconds() / 3600
            passed = age_hours <= max_age_hours
            results.append(ValidationResult(
                rule_id="SLA_001",
                rule_name="freshness_check",
                column=None,
                passed=passed,
                severity="ERROR" if not passed else "INFO",
                message=f"Data age: {age_hours:.1f}h (max: {max_age_hours}h)"
            ))
        
        # Completeness check
        completeness = sla.get('completeness', {})
        min_records = completeness.get('min_record_count')
        if min_records:
            passed = record_count >= min_records
            results.append(ValidationResult(
                rule_id="SLA_002",
                rule_name="record_count_check",
                column=None,
                passed=passed,
                severity="WARNING" if not passed else "INFO",
                message=f"Record count: {record_count} (min: {min_records})"
            ))
        
        return results
    
    def generate_report_summary(
        self, 
        report: ContractValidationReport
    ) -> str:
        """Generate a human-readable summary of validation report."""
        lines = [
            "=" * 70,
            f"CONTRACT VALIDATION REPORT",
            "=" * 70,
            f"Contract ID:     {report.contract_id}",
            f"Version:         {report.contract_version}",
            f"Table:           {report.table}",
            f"Validated At:    {report.validated_at}",
            "-" * 70,
            f"Overall Status:  {report.overall_status}",
            f"Quality Score:   {report.data_quality_score}%",
            f"Total Rules:     {report.total_rules}",
            f"Passed:          {report.passed_rules}",
            f"Failed:          {report.failed_rules}",
            f"Warnings:        {report.warning_rules}",
            "-" * 70,
            "DETAILS:",
        ]
        
        for result in report.results:
            status = "✓" if result.passed else "✗"
            col_info = f" ({result.column})" if result.column else ""
            lines.append(f"  {status} [{result.severity}] {result.rule_name}{col_info}")
            lines.append(f"      {result.message}")
        
        lines.append("=" * 70)
        
        return "\n".join(lines)


def validate_demo_data(data: Dict[str, List[Dict]]) -> None:
    """Validate the generated demo data against contracts."""
    validator = ContractValidator(contracts_path="contracts")
    
    # Validate Salesforce data
    if "salesforce_accounts" in data:
        print("\nValidating Salesforce Account data...")
        report = validator.validate_contract(
            "salesforce_account_v1",
            data["salesforce_accounts"]
        )
        print(validator.generate_report_summary(report))
    
    # Validate Oracle data
    if "oracle_customers" in data:
        print("\nValidating Oracle Customer data...")
        report = validator.validate_contract(
            "oracle_customer_v1",
            data["oracle_customers"]
        )
        print(validator.generate_report_summary(report))
    
    # Validate Golden Customer data (if available)
    if "golden_customers" in data:
        print("\nValidating Golden Customer data...")
        report = validator.validate_contract(
            "golden_customer_v1",
            data["golden_customers"]
        )
        print(validator.generate_report_summary(report))


if __name__ == "__main__":
    from synthetic_data_generator import generate_demo_data
    
    print("Generating demo data...")
    data = generate_demo_data(customer_count=1000, product_count=5000)
    
    print("\nValidating data against contracts...")
    validate_demo_data(data)
