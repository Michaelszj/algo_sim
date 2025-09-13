#!/bin/bash
# 统一回测入口脚本
# 用法: ./run_strategy.sh --strategy strategies/strategy_mymethod.py --data data/daily --start 2020-01-01 --end 2025-09-01 --save results/outdir

set -e  # 遇到错误立即退出

# 默认参数
INITIAL_CAPITAL=100000
COMMISSION=0.001
SLIPPAGE=0.0005
MAX_POSITIONS=10
RISK_FREE_RATE=0.02
VERBOSE=false
USE_VENV=true
PYTHON_ENV=""

# 颜色输出
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# 日志函数
log_info() {
    echo -e "${BLUE}[INFO]${NC} $1"
}

log_success() {
    echo -e "${GREEN}[SUCCESS]${NC} $1"
}

log_warning() {
    echo -e "${YELLOW}[WARNING]${NC} $1"
}

log_error() {
    echo -e "${RED}[ERROR]${NC} $1"
}

# 显示帮助信息
show_help() {
    cat << EOF
回测脚本

用法:
    $0 [选项]

选项:
    --strategy FILE        策略文件路径 (必需)
    --data DIR            数据目录 (必需)
    --start DATE          开始日期，格式: YYYY-MM-DD (必需)
    --end DATE            结束日期，格式: YYYY-MM-DD (必需)
    --save DIR            结果保存目录 (必需)
    --initial-capital N   初始资金 (默认: 100000)
    --commission RATE     手续费率 (默认: 0.001)
    --slippage RATE       滑点率 (默认: 0.0005)
    --max-positions N     最大持仓数 (默认: 10)
    --risk-free-rate RATE 无风险利率 (默认: 0.02)
    --python-env ENV      Python环境路径 (可选)
    --no-venv             不使用虚拟环境
    --verbose             详细输出
    --help                显示此帮助信息

示例:
    # 基本回测
    $0 --strategy strategies/strategy_mymethod.py --data data/daily --start 2020-01-01 --end 2024-12-31 --save results/test1
    
    # 自定义参数
    $0 --strategy strategies/strategy_mymethod.py --data data/daily --start 2020-01-01 --end 2024-12-31 --save results/test2 --initial-capital 200000 --commission 0.002
    
    # 使用指定Python环境
    $0 --strategy strategies/strategy_mymethod.py --data data/daily --start 2020-01-01 --end 2024-12-31 --save results/test3 --python-env /path/to/python

注意事项:
    - 策略文件必须实现BaseStrategy接口
    - 数据目录应包含.parquet格式的股票数据文件
    - 结果将保存为HTML报告和JSON数据
    - 支持日线和分钟级回测
EOF
}

# 解析命令行参数
parse_args() {
    while [[ $# -gt 0 ]]; do
        case $1 in
            --strategy)
                STRATEGY_FILE="$2"
                shift 2
                ;;
            --data)
                DATA_DIR="$2"
                shift 2
                ;;
            --start)
                START_DATE="$2"
                shift 2
                ;;
            --end)
                END_DATE="$2"
                shift 2
                ;;
            --save)
                SAVE_DIR="$2"
                shift 2
                ;;
            --initial-capital)
                INITIAL_CAPITAL="$2"
                shift 2
                ;;
            --commission)
                COMMISSION="$2"
                shift 2
                ;;
            --slippage)
                SLIPPAGE="$2"
                shift 2
                ;;
            --max-positions)
                MAX_POSITIONS="$2"
                shift 2
                ;;
            --risk-free-rate)
                RISK_FREE_RATE="$2"
                shift 2
                ;;
            --python-env)
                PYTHON_ENV="$2"
                shift 2
                ;;
            --no-venv)
                USE_VENV=false
                shift
                ;;
            --verbose)
                VERBOSE=true
                shift
                ;;
            --help)
                show_help
                exit 0
                ;;
            *)
                log_error "未知参数: $1"
                show_help
                exit 1
                ;;
        esac
    done
}

# 验证参数
validate_args() {
    local errors=0
    
    if [[ -z "$STRATEGY_FILE" ]]; then
        log_error "缺少必需参数: --strategy"
        errors=$((errors + 1))
    fi
    
    if [[ -z "$DATA_DIR" ]]; then
        log_error "缺少必需参数: --data"
        errors=$((errors + 1))
    fi
    
    if [[ -z "$START_DATE" ]]; then
        log_error "缺少必需参数: --start"
        errors=$((errors + 1))
    fi
    
    if [[ -z "$END_DATE" ]]; then
        log_error "缺少必需参数: --end"
        errors=$((errors + 1))
    fi
    
    if [[ -z "$SAVE_DIR" ]]; then
        log_error "缺少必需参数: --save"
        errors=$((errors + 1))
    fi
    
    # 验证策略文件
    if [[ ! -f "$STRATEGY_FILE" ]]; then
        log_error "策略文件不存在: $STRATEGY_FILE"
        errors=$((errors + 1))
    fi
    
    # 验证数据目录
    if [[ ! -d "$DATA_DIR" ]]; then
        log_error "数据目录不存在: $DATA_DIR"
        errors=$((errors + 1))
    fi
    
    # 验证日期格式
    if ! date -d "$START_DATE" >/dev/null 2>&1; then
        log_error "无效的开始日期格式: $START_DATE (请使用 YYYY-MM-DD)"
        errors=$((errors + 1))
    fi
    
    if ! date -d "$END_DATE" >/dev/null 2>&1; then
        log_error "无效的结束日期格式: $END_DATE (请使用 YYYY-MM-DD)"
        errors=$((errors + 1))
    fi
    
    # 验证日期范围
    if [[ "$START_DATE" > "$END_DATE" ]]; then
        log_error "开始日期不能晚于结束日期"
        errors=$((errors + 1))
    fi
    
    if [[ $errors -gt 0 ]]; then
        log_error "参数验证失败，共 $errors 个错误"
        exit 1
    fi
}

# 检查依赖
check_dependencies() {
    log_info "检查依赖..."
    
    # 检查Python
    if [[ -n "$PYTHON_ENV" ]]; then
        PYTHON_CMD="$PYTHON_ENV"
    else
        PYTHON_CMD="python3"
    fi
    
    if ! command -v "$PYTHON_CMD" &> /dev/null; then
        log_error "未找到Python: $PYTHON_CMD"
        exit 1
    fi
    
    # 检查pip包
    local required_packages=("pandas" "numpy" "matplotlib" "seaborn" "pyarrow")
    for package in "${required_packages[@]}"; do
        if ! "$PYTHON_CMD" -c "import $package" 2>/dev/null; then
            log_warning "缺少Python包: $package"
            log_info "正在安装 $package..."
            "$PYTHON_CMD" -m pip install "$package" || {
                log_error "安装 $package 失败"
                exit 1
            }
        fi
    done
    
    # 检查backtesting包
    if ! "$PYTHON_CMD" -c "import backtesting" 2>/dev/null; then
        log_info "安装backtesting包..."
        "$PYTHON_CMD" -m pip install backtesting || {
            log_warning "backtesting包安装失败，将使用内置回测框架"
        }
    fi
    
    log_success "依赖检查完成"
}

# 设置Python环境
setup_python_env() {
    if [[ "$USE_VENV" == "true" && -z "$PYTHON_ENV" ]]; then
        # 检查是否存在虚拟环境
        if [[ -d "venv" ]]; then
            log_info "激活现有虚拟环境..."
            source venv/bin/activate 2>/dev/null || {
                log_warning "无法激活虚拟环境，使用系统Python"
                USE_VENV=false
            }
        else
            log_info "创建虚拟环境..."
            python3 -m venv venv
            source venv/bin/activate
            log_info "安装依赖包..."
            pip install pandas numpy matplotlib seaborn pyarrow backtesting
        fi
    fi
}

# 创建结果目录
setup_result_dir() {
    # 创建带时间戳的结果目录
    TIMESTAMP=$(date +"%Y%m%d_%H%M%S")
    RESULT_DIR="$SAVE_DIR/$TIMESTAMP"
    mkdir -p "$RESULT_DIR"
    
    log_info "结果目录: $RESULT_DIR"
}

# 生成回测脚本
generate_backtest_script() {
    local script_file="$RESULT_DIR/backtest_runner.py"
    
    cat > "$script_file" << EOF
#!/usr/bin/env python3
"""
回测运行脚本 - 自动生成
"""

import sys
import os
import json
import pandas as pd
import numpy as np
from datetime import datetime
from pathlib import Path
import logging

# 添加项目根目录到Python路径
project_root = Path(__file__).parent.parent.parent
sys.path.insert(0, str(project_root))

# 导入策略模板
from templates.strategy_template import BaseStrategy, create_strategy

# 设置日志
logging.basicConfig(
    level=logging.INFO,
    format='%(asctime)s - %(levelname)s - %(message)s',
    handlers=[
        logging.FileHandler('$RESULT_DIR/backtest.log'),
        logging.StreamHandler()
    ]
)
logger = logging.getLogger(__name__)

def load_data(data_dir, start_date, end_date):
    """加载数据"""
    data = {}
    data_path = Path(data_dir)
    
    for file_path in data_path.glob("*.parquet"):
        ticker = file_path.stem
        try:
            df = pd.read_parquet(file_path)
            df.index = pd.to_datetime(df.index)
            
            # 过滤日期范围
            df = df[(df.index >= start_date) & (df.index <= end_date)]
            
            if not df.empty:
                data[ticker] = df
                logger.info(f"加载 {ticker}: {len(df)} 行数据")
            else:
                logger.warning(f"{ticker} 在指定日期范围内无数据")
                
        except Exception as e:
            logger.error(f"加载 {ticker} 数据失败: {e}")
    
    return data

def run_backtest():
    """运行回测"""
    logger.info("开始回测...")
    
    # 加载数据
    data = load_data("$DATA_DIR", "$START_DATE", "$END_DATE")
    
    if not data:
        logger.error("没有可用的数据")
        return False
    
    # 动态导入策略
    strategy_path = Path("$STRATEGY_FILE")
    if not strategy_path.exists():
        logger.error(f"策略文件不存在: {strategy_path}")
        return False
    
    # 导入策略模块
    import importlib.util
    spec = importlib.util.spec_from_file_location("strategy_module", strategy_path)
    strategy_module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(strategy_module)
    
    # 查找策略类
    strategy_class = None
    for name, obj in strategy_module.__dict__.items():
        if (isinstance(obj, type) and 
            issubclass(obj, BaseStrategy) and 
            obj != BaseStrategy):
            strategy_class = obj
            break
    
    if strategy_class is None:
        logger.error("未找到有效的策略类")
        return False
    
    # 创建策略实例
    strategy = strategy_class()
    
    # 运行回测
    try:
        strategy.on_start(data, $INITIAL_CAPITAL)
        
        # 获取所有日期
        all_dates = set()
        for df in data.values():
            all_dates.update(df.index)
        all_dates = sorted(all_dates)
        
        # 逐日回测
        for date in all_dates:
            current_data = {}
            for ticker, df in data.items():
                current_data[ticker] = df[df.index <= date]
            
            strategy.on_bar(current_data, date)
        
        strategy.on_end(data)
        
        # 保存结果
        save_results(strategy, data)
        
        logger.info("回测完成")
        return True
        
    except Exception as e:
        logger.error(f"回测失败: {e}")
        return False

def save_results(strategy, data):
    """保存回测结果"""
    # 保存交易记录
    if strategy.trades:
        trades_df = pd.DataFrame(strategy.trades)
        trades_df.to_csv("$RESULT_DIR/trades.csv", index=False)
    
    # 保存性能指标
    metrics = strategy.performance_metrics
    metrics['strategy_name'] = strategy.name
    metrics['start_date'] = "$START_DATE"
    metrics['end_date'] = "$END_DATE"
    metrics['initial_capital'] = $INITIAL_CAPITAL
    metrics['commission'] = $COMMISSION
    metrics['slippage'] = $SLIPPAGE
    
    with open("$RESULT_DIR/metrics.json", 'w') as f:
        json.dump(metrics, f, indent=2, default=str)
    
    # 生成HTML报告
    generate_html_report(strategy, data, metrics)

def generate_html_report(strategy, data, metrics):
    """生成HTML报告"""
    html_content = f"""
<!DOCTYPE html>
<html>
<head>
    <title>回测报告 - {strategy.name}</title>
    <style>
        body {{ font-family: Arial, sans-serif; margin: 40px; }}
        .header {{ background-color: #f0f0f0; padding: 20px; border-radius: 5px; }}
        .metrics {{ display: grid; grid-template-columns: repeat(auto-fit, minmax(200px, 1fr)); gap: 20px; margin: 20px 0; }}
        .metric {{ background-color: #f9f9f9; padding: 15px; border-radius: 5px; text-align: center; }}
        .metric-value {{ font-size: 24px; font-weight: bold; color: #333; }}
        .metric-label {{ font-size: 14px; color: #666; margin-top: 5px; }}
        .trades {{ margin-top: 30px; }}
        table {{ width: 100%; border-collapse: collapse; }}
        th, td {{ border: 1px solid #ddd; padding: 8px; text-align: left; }}
        th {{ background-color: #f2f2f2; }}
    </style>
</head>
<body>
    <div class="header">
        <h1>回测报告</h1>
        <p><strong>策略:</strong> {strategy.name}</p>
        <p><strong>时间范围:</strong> $START_DATE 到 $END_DATE</p>
        <p><strong>初始资金:</strong> ${INITIAL_CAPITAL:,}</p>
        <p><strong>生成时间:</strong> {datetime.now().strftime('%Y-%m-%d %H:%M:%S')}</p>
    </div>
    
    <div class="metrics">
        <div class="metric">
            <div class="metric-value">{metrics.get('total_return', 0):.2%}</div>
            <div class="metric-label">总收益率</div>
        </div>
        <div class="metric">
            <div class="metric-value">{metrics.get('annual_return', 0):.2%}</div>
            <div class="metric-label">年化收益率</div>
        </div>
        <div class="metric">
            <div class="metric-value">{metrics.get('sharpe_ratio', 0):.2f}</div>
            <div class="metric-label">夏普比率</div>
        </div>
        <div class="metric">
            <div class="metric-value">{metrics.get('max_drawdown', 0):.2%}</div>
            <div class="metric-label">最大回撤</div>
        </div>
        <div class="metric">
            <div class="metric-value">{metrics.get('volatility', 0):.2%}</div>
            <div class="metric-label">年化波动率</div>
        </div>
        <div class="metric">
            <div class="metric-value">{metrics.get('win_rate', 0):.2%}</div>
            <div class="metric-label">胜率</div>
        </div>
    </div>
    
    <div class="trades">
        <h2>交易记录</h2>
        <p>总交易次数: {len(strategy.trades)}</p>
        <p>最终组合价值: ${metrics.get('final_value', 0):,.2f}</p>
    </div>
</body>
</html>
"""
    
    with open("$RESULT_DIR/report.html", 'w', encoding='utf-8') as f:
        f.write(html_content)

if __name__ == "__main__":
    success = run_backtest()
    sys.exit(0 if success else 1)
EOF
    
    chmod +x "$script_file"
    log_info "生成回测脚本: $script_file"
}

# 执行回测
run_backtest() {
    log_info "开始回测..."
    log_info "策略文件: $STRATEGY_FILE"
    log_info "数据目录: $DATA_DIR"
    log_info "时间范围: $START_DATE 到 $END_DATE"
    log_info "初始资金: $INITIAL_CAPITAL"
    
    # 生成并执行回测脚本
    generate_backtest_script
    
    local backtest_script="$RESULT_DIR/backtest_runner.py"
    
    if [[ "$VERBOSE" == "true" ]]; then
        "$PYTHON_CMD" "$backtest_script"
    else
        "$PYTHON_CMD" "$backtest_script" > "$RESULT_DIR/backtest_output.log" 2>&1
    fi
    
    if [[ $? -eq 0 ]]; then
        log_success "回测完成"
        log_info "结果保存在: $RESULT_DIR"
        log_info "查看报告: $RESULT_DIR/report.html"
        return 0
    else
        log_error "回测失败"
        log_info "查看日志: $RESULT_DIR/backtest.log"
        return 1
    fi
}

# 保存运行参数
save_run_params() {
    local params_file="$RESULT_DIR/run_params.json"
    
    cat > "$params_file" << EOF
{
    "strategy_file": "$STRATEGY_FILE",
    "data_dir": "$DATA_DIR",
    "start_date": "$START_DATE",
    "end_date": "$END_DATE",
    "initial_capital": $INITIAL_CAPITAL,
    "commission": $COMMISSION,
    "slippage": $SLIPPAGE,
    "max_positions": $MAX_POSITIONS,
    "risk_free_rate": $RISK_FREE_RATE,
    "run_time": "$(date -Iseconds)",
    "git_commit": "$(git rev-parse HEAD 2>/dev/null || echo 'unknown')"
}
EOF
    
    log_info "运行参数已保存: $params_file"
}

# 主函数
main() {
    log_info "=== 回测脚本 ==="
    
    # 解析参数
    parse_args "$@"
    
    # 验证参数
    validate_args
    
    # 检查依赖
    check_dependencies
    
    # 设置Python环境
    setup_python_env
    
    # 创建结果目录
    setup_result_dir
    
    # 保存运行参数
    save_run_params
    
    # 执行回测
    if run_backtest; then
        log_success "所有任务完成"
        exit 0
    else
        log_error "任务失败"
        exit 1
    fi
}

# 脚本入口
if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    main "$@"
fi
