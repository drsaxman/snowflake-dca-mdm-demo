"""
Snowflake MDM Dashboard - Streamlit in Snowflake Application
=============================================================

This Streamlit app provides:
- MDM Health Dashboard
- Customer 360 View
- Match Review Queue
- Data Quality Scorecard
- Cortex Analyst Integration

Deploy: Run sql/09_streamlit_app.sql then upload this file to the stage
"""

import streamlit as st
import pandas as pd
from snowflake.snowpark.context import get_active_session

# ═══════════════════════════════════════════════════════════════════════════
# PAGE CONFIGURATION
# ═══════════════════════════════════════════════════════════════════════════

st.set_page_config(
    page_title="Snowflake MDM Dashboard",
    page_icon="❄️",
    layout="wide",
    initial_sidebar_state="expanded"
)

# Custom CSS for MDM-themed styling
st.markdown("""
<style>
    /* Main theme colors */
    :root {
        --mdm-primary: #29B5E8;
        --mdm-secondary: #7C3AED;
        --mdm-success: #10B981;
        --mdm-warning: #F59E0B;
        --mdm-error: #EF4444;
    }
    
    /* Header styling */
    .main-header {
        font-size: 2.5rem;
        font-weight: 700;
        background: linear-gradient(90deg, #29B5E8 0%, #7C3AED 100%);
        -webkit-background-clip: text;
        -webkit-text-fill-color: transparent;
        margin-bottom: 1rem;
    }
    
    /* KPI cards */
    .kpi-card {
        background: linear-gradient(135deg, #1a1a2e 0%, #16213e 100%);
        border-radius: 12px;
        padding: 1.5rem;
        text-align: center;
        border: 1px solid #333;
    }
    
    .kpi-value {
        font-size: 2.5rem;
        font-weight: 700;
        color: #29B5E8;
    }
    
    .kpi-label {
        font-size: 0.9rem;
        color: #888;
        text-transform: uppercase;
    }
    
    /* Health indicators */
    .health-healthy { color: #10B981; }
    .health-warning { color: #F59E0B; }
    .health-critical { color: #EF4444; }
    
    /* Sidebar styling */
    .sidebar-stat {
        background: #1a1a2e;
        border-radius: 8px;
        padding: 1rem;
        margin: 0.5rem 0;
        text-align: center;
    }
</style>
""", unsafe_allow_html=True)

# ═══════════════════════════════════════════════════════════════════════════
# DATABASE CONNECTION
# ═══════════════════════════════════════════════════════════════════════════

@st.cache_resource
def get_session():
    """Get Snowpark session"""
    return get_active_session()

session = get_session()

# ═══════════════════════════════════════════════════════════════════════════
# DATA LOADING FUNCTIONS
# ═══════════════════════════════════════════════════════════════════════════

@st.cache_data(ttl=300)  # Cache for 5 minutes
def load_mdm_kpis():
    """Load MDM dashboard KPIs"""
    try:
        df = session.sql("SELECT * FROM GOVERNANCE.OBSERVABILITY.VW_MDM_DASHBOARD_KPIS").to_pandas()
        return df.iloc[0] if len(df) > 0 else None
    except Exception as e:
        st.error(f"Error loading KPIs: {e}")
        return None

@st.cache_data(ttl=300)
def load_customer_360(limit=100):
    """Load Customer 360 data"""
    try:
        return session.sql(f"""
            SELECT * FROM SEM_DEV.SEM_SALES_OPS.VW_CUSTOMER_360
            ORDER BY ANNUAL_REVENUE DESC NULLS LAST
            LIMIT {limit}
        """).to_pandas()
    except Exception as e:
        st.error(f"Error loading Customer 360: {e}")
        return pd.DataFrame()

@st.cache_data(ttl=60)
def load_match_review_queue():
    """Load pending match reviews"""
    try:
        return session.sql("""
            SELECT * FROM SEM_DEV.SEM_MDM.VW_MATCH_REVIEW_QUEUE
            ORDER BY QUEUE_PRIORITY, HOURS_IN_QUEUE DESC
            LIMIT 100
        """).to_pandas()
    except Exception as e:
        st.error(f"Error loading review queue: {e}")
        return pd.DataFrame()

@st.cache_data(ttl=300)
def load_quality_scorecard():
    """Load data quality scorecard"""
    try:
        return session.sql("""
            SELECT * FROM GOVERNANCE.OBSERVABILITY.VW_DATA_QUALITY_SCORECARD
        """).to_pandas()
    except Exception as e:
        st.error(f"Error loading quality scorecard: {e}")
        return pd.DataFrame()

@st.cache_data(ttl=300)
def load_quality_by_source():
    """Load data quality by source system"""
    try:
        return session.sql("""
            SELECT * FROM SEM_DEV.SEM_MDM.VW_DATA_QUALITY_BY_SOURCE
        """).to_pandas()
    except Exception as e:
        st.error(f"Error loading quality by source: {e}")
        return pd.DataFrame()

# ═══════════════════════════════════════════════════════════════════════════
# SIDEBAR
# ═══════════════════════════════════════════════════════════════════════════

with st.sidebar:
    st.image("https://www.snowflake.com/wp-content/themes/flavor/assets/img/snowflake-logo.svg", width=200)
    st.markdown("## 🔮 MDM Dashboard")
    st.divider()
    
    # Quick stats
    kpis = load_mdm_kpis()
    if kpis is not None:
        st.markdown("### Quick Stats")
        
        col1, col2 = st.columns(2)
        with col1:
            st.metric("Golden Customers", f"{kpis.get('TOTAL_GOLDEN_CUSTOMERS', 0):,}")
        with col2:
            st.metric("Pending Reviews", f"{kpis.get('PENDING_REVIEWS', 0):,}")
        
        # Health status indicator
        health_status = kpis.get('MDM_HEALTH_STATUS', 'UNKNOWN')
        if health_status == 'HEALTHY':
            st.success(f"🟢 MDM Health: {health_status}")
        elif health_status == 'WARNING':
            st.warning(f"🟡 MDM Health: {health_status}")
        else:
            st.error(f"🔴 MDM Health: {health_status}")
    
    st.divider()
    
    # Navigation
    page = st.radio(
        "Navigate to:",
        ["🏠 Dashboard", "👥 Customer 360", "🔍 Match Review", "📊 Data Quality", "ℹ️ About"],
        label_visibility="collapsed"
    )

# ═══════════════════════════════════════════════════════════════════════════
# MAIN CONTENT
# ═══════════════════════════════════════════════════════════════════════════

if page == "🏠 Dashboard":
    st.markdown('<h1 class="main-header">MDM Health Dashboard</h1>', unsafe_allow_html=True)
    
    kpis = load_mdm_kpis()
    
    if kpis is not None:
        # KPI Cards Row 1
        col1, col2, col3, col4 = st.columns(4)
        
        with col1:
            st.metric(
                label="Total Golden Customers",
                value=f"{kpis.get('TOTAL_GOLDEN_CUSTOMERS', 0):,}",
                delta=None
            )
        
        with col2:
            st.metric(
                label="Match Rate",
                value=f"{kpis.get('MATCH_RATE_PCT', 0):.1f}%",
                delta=None
            )
        
        with col3:
            st.metric(
                label="Auto-Merge Rate",
                value=f"{kpis.get('AUTO_MERGE_RATE_PCT', 0):.1f}%",
                delta=None
            )
        
        with col4:
            st.metric(
                label="Pending Reviews",
                value=f"{kpis.get('PENDING_REVIEWS', 0):,}",
                delta=None
            )
        
        st.divider()
        
        # KPI Cards Row 2
        col1, col2, col3, col4 = st.columns(4)
        
        with col1:
            st.metric(
                label="Avg Completeness",
                value=f"{kpis.get('AVG_COMPLETENESS_PCT', 0):.1f}%",
                delta=None
            )
        
        with col2:
            st.metric(
                label="High Quality Records",
                value=f"{kpis.get('HIGH_QUALITY_PCT', 0):.1f}%",
                delta=None
            )
        
        with col3:
            st.metric(
                label="Multi-Source Records",
                value=f"{kpis.get('MULTI_SOURCE_PCT', 0):.1f}%",
                delta=None
            )
        
        with col4:
            st.metric(
                label="Avg Sources/Golden",
                value=f"{kpis.get('AVG_SOURCES_PER_GOLDEN', 0):.2f}",
                delta=None
            )
        
        st.divider()
        
        # Quality by Source
        st.subheader("📈 Data Quality by Source System")
        
        quality_df = load_quality_by_source()
        if not quality_df.empty:
            st.dataframe(
                quality_df,
                use_container_width=True,
                hide_index=True
            )
    else:
        st.warning("Unable to load MDM KPIs. Please check database connections.")

elif page == "👥 Customer 360":
    st.markdown('<h1 class="main-header">Customer 360 View</h1>', unsafe_allow_html=True)
    
    # Filters
    col1, col2, col3 = st.columns(3)
    with col1:
        industry_filter = st.text_input("Filter by Industry", "")
    with col2:
        state_filter = st.text_input("Filter by State", "")
    with col3:
        limit = st.slider("Max Records", 10, 500, 100)
    
    # Load and display data
    customers = load_customer_360(limit)
    
    if not customers.empty:
        # Apply filters
        if industry_filter:
            customers = customers[customers['INDUSTRY'].str.contains(industry_filter, case=False, na=False)]
        if state_filter:
            customers = customers[customers['BILLING_STATE'].str.contains(state_filter, case=False, na=False)]
        
        st.dataframe(
            customers,
            use_container_width=True,
            hide_index=True,
            column_config={
                "ANNUAL_REVENUE": st.column_config.NumberColumn(
                    "Annual Revenue",
                    format="$%d"
                ),
                "COMPLETENESS_SCORE": st.column_config.ProgressColumn(
                    "Completeness",
                    min_value=0,
                    max_value=1
                )
            }
        )
        
        st.info(f"Showing {len(customers)} customers")
    else:
        st.warning("No customer data available.")

elif page == "🔍 Match Review":
    st.markdown('<h1 class="main-header">Match Review Queue</h1>', unsafe_allow_html=True)
    
    reviews = load_match_review_queue()
    
    if not reviews.empty:
        # Summary metrics
        col1, col2, col3 = st.columns(3)
        with col1:
            st.metric("Total Pending", len(reviews))
        with col2:
            high_priority = len(reviews[reviews['QUEUE_PRIORITY'] == 1])
            st.metric("High Priority", high_priority)
        with col3:
            avg_hours = reviews['HOURS_IN_QUEUE'].mean()
            st.metric("Avg Hours in Queue", f"{avg_hours:.1f}")
        
        st.divider()
        
        # Review queue table
        st.subheader("📋 Pending Reviews")
        st.dataframe(
            reviews[[
                'SOURCE_A', 'NAME_A', 'SOURCE_B', 'NAME_B', 
                'COMPOSITE_SCORE', 'MATCH_DECISION', 'AI_DECISION',
                'QUEUE_PRIORITY', 'HOURS_IN_QUEUE'
            ]],
            use_container_width=True,
            hide_index=True,
            column_config={
                "COMPOSITE_SCORE": st.column_config.ProgressColumn(
                    "Match Score",
                    min_value=0,
                    max_value=1
                )
            }
        )
    else:
        st.success("🎉 No pending reviews! All caught up.")

elif page == "📊 Data Quality":
    st.markdown('<h1 class="main-header">Data Quality Scorecard</h1>', unsafe_allow_html=True)
    
    scorecard = load_quality_scorecard()
    
    if not scorecard.empty:
        for _, row in scorecard.iterrows():
            st.subheader(f"📊 {row['ENTITY_TYPE']} Quality")
            
            col1, col2, col3, col4 = st.columns(4)
            
            with col1:
                st.metric("Total Records", f"{row['TOTAL_RECORDS']:,}")
            with col2:
                st.metric("Completeness", f"{row['OVERALL_COMPLETENESS']*100:.1f}%")
            with col3:
                st.metric("Multi-Source", f"{row['MULTI_SOURCE_COUNT']:,}")
            with col4:
                st.metric("Avg Sources", f"{row['AVG_SOURCE_COUNT']:.2f}")
            
            # Completeness breakdown
            st.markdown("**Attribute Completeness:**")
            completeness_data = {
                "Name": row.get('NAME_COMPLETENESS', 0) * 100,
                "Address/MFG#": row.get('ADDRESS_COMPLETENESS', 0) * 100,
                "Phone/UPC": row.get('PHONE_COMPLETENESS', 0) * 100,
                "Email/MFG": row.get('EMAIL_COMPLETENESS', 0) * 100,
                "Industry/Cat": row.get('INDUSTRY_COMPLETENESS', 0) * 100
            }
            
            completeness_df = pd.DataFrame({
                'Attribute': completeness_data.keys(),
                'Completeness %': completeness_data.values()
            })
            
            st.bar_chart(completeness_df.set_index('Attribute'))
            
            st.divider()
    else:
        st.warning("No quality data available.")

elif page == "ℹ️ About":
    st.markdown('<h1 class="main-header">About Snowflake MDM Demo</h1>', unsafe_allow_html=True)
    
    st.markdown("""
    ## 🎯 Overview
    
    This demo showcases **Master Data Management (MDM)** capabilities in Snowflake, featuring:
    
    - **12,000 synthetic customer records** with realistic duplicates
    - **100,000 product records** from building materials suppliers
    - **ML-powered fuzzy matching** for entity resolution
    - **AI entity classification** using Snowflake Cortex
    - **Golden Record management** with survivorship rules
    - **SCD Type 2 and Type 6** history tracking
    
    ## 🏗️ Architecture
    
    ```
    SOURCE SYSTEMS          RAW LAYER           MDM MATCHING         GOLDEN RECORDS        SEMANTIC
    ┌─────────────┐        ┌──────────┐        ┌─────────────┐      ┌──────────────┐      ┌──────────┐
    │ Salesforce  │───────▶│ SCD      │───────▶│ Blocking    │─────▶│ Survivorship │─────▶│ Customer │
    │ Oracle      │        │ Type 2   │        │ Scoring     │      │ Golden ID    │      │ 360      │
    │ Ferguson    │        │ History  │        │ AI/ML Match │      │ Xref Links   │      │ Revenue  │
    └─────────────┘        └──────────┘        └─────────────┘      └──────────────┘      └──────────┘
    ```
    
    ## 👥 Target Users
    
    | Persona | Use Cases |
    |---------|-----------|
    | **Sales Ops** | Customer 360, duplicate management |
    | **Finance** | Revenue by master customer, credit risk |
    | **Marketing** | Segment analytics, campaign targeting |
    
    ## 🔗 Resources
    
    - [Project README](/README.md)
    - [Architecture Documentation](/docs/ARCHITECTURE.md)
    - [Snowflake Horizon Governance](https://www.snowflake.com/en/data-cloud/horizon/)
    - [Snowflake Cortex AI](https://docs.snowflake.com/en/user-guide/snowflake-cortex)
    """)
    
    st.divider()
    
    st.markdown("""
    <div style="text-align: center; color: #888;">
        <p>Built with ❄️ Snowflake + 🎈 Streamlit</p>
        <p>© 2026 Snowflake MDM Demo</p>
    </div>
    """, unsafe_allow_html=True)
