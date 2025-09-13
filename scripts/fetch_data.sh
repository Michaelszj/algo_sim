#!/bin/bash
# 统一下载入口脚本
# 用法: ./fetch_data.sh --tickers AAPL,NVDA,MSFT --start 2020-01-01 --end 2024-12-31 --freq daily

set -e  # 遇到错误立即退出

# 默认参数
MAX_WORKERS=3
OUTDIR=""
VERBOSE=false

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
数据下载脚本

用法:
    $0 [选项]

选项:
    --tickers TICKERS     逗号分隔的ticker列表 (必需)
    --start DATE          开始日期，格式: YYYY-MM-DD (必需)
    --end DATE            结束日期，格式: YYYY-MM-DD (必需)
    --freq FREQUENCY      数据频率: daily, minute (必需)
    --outdir DIR          输出目录 (默认: data/<freq>)
    --max-workers N       最大并发数 (默认: 3)
    --verbose             详细输出
    --help                显示此帮助信息

示例:
    # 下载日线数据
    $0 --tickers AAPL,NVDA,MSFT --start 2020-01-01 --end 2024-12-31 --freq daily
    
    # 下载分钟数据到指定目录
    $0 --tickers AAPL --start 2024-01-01 --end 2024-01-07 --freq minute --outdir data/custom
    
    # 使用更多并发数
    $0 --tickers AAPL,NVDA,MSFT,GOOGL --start 2020-01-01 --end 2024-12-31 --freq daily --max-workers 5

注意事项:
    - yfinance的分钟数据有7天限制，仅适用于短期数据
    - 建议并发数不超过5，避免触发API限制
    - 数据会保存为parquet格式，包含复权价格和元信息
EOF
}

# 解析命令行参数
parse_args() {
    while [[ $# -gt 0 ]]; do
        case $1 in
            --tickers)
                TICKERS="$2"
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
            --freq)
                FREQ="$2"
                shift 2
                ;;
            --outdir)
                OUTDIR="$2"
                shift 2
                ;;
            --max-workers)
                MAX_WORKERS="$2"
                shift 2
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
    
    if [[ -z "$TICKERS" ]]; then
        log_error "缺少必需参数: --tickers"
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
    
    if [[ -z "$FREQ" ]]; then
        log_error "缺少必需参数: --freq"
        errors=$((errors + 1))
    fi
    
    # 验证频率
    if [[ "$FREQ" != "daily" && "$FREQ" != "minute" ]]; then
        log_error "无效的频率: $FREQ (支持: daily, minute)"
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
    
    # 验证并发数
    if ! [[ "$MAX_WORKERS" =~ ^[0-9]+$ ]] || [[ "$MAX_WORKERS" -lt 1 ]] || [[ "$MAX_WORKERS" -gt 10 ]]; then
        log_error "无效的并发数: $MAX_WORKERS (范围: 1-10)"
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
    if ! command -v python3 &> /dev/null; then
        log_error "未找到python3，请先安装Python 3.7+"
        exit 1
    fi
    
    # 检查pip包
    local required_packages=("yfinance" "pandas" "pyarrow")
    for package in "${required_packages[@]}"; do
        if ! python3 -c "import $package" 2>/dev/null; then
            log_warning "缺少Python包: $package"
            log_info "正在安装 $package..."
            pip3 install "$package" || {
                log_error "安装 $package 失败"
                exit 1
            }
        fi
    done
    
    log_success "依赖检查完成"
}

# 设置输出目录
setup_output_dir() {
    if [[ -z "$OUTDIR" ]]; then
        OUTDIR="data/$FREQ"
    fi
    
    # 创建输出目录
    mkdir -p "$OUTDIR"
    log_info "输出目录: $OUTDIR"
}

# 执行下载
run_download() {
    log_info "开始下载数据..."
    log_info "Tickers: $TICKERS"
    log_info "时间范围: $START_DATE 到 $END_DATE"
    log_info "频率: $FREQ"
    log_info "并发数: $MAX_WORKERS"
    
    # 构建Python命令
    local python_cmd="python3 scripts/fetch_yf.py"
    python_cmd="$python_cmd --tickers '$TICKERS'"
    python_cmd="$python_cmd --start '$START_DATE'"
    python_cmd="$python_cmd --end '$END_DATE'"
    python_cmd="$python_cmd --freq '$FREQ'"
    python_cmd="$python_cmd --outdir '$OUTDIR'"
    python_cmd="$python_cmd --max-workers $MAX_WORKERS"
    
    if [[ "$VERBOSE" == "true" ]]; then
        python_cmd="$python_cmd --verbose"
    fi
    
    # 执行下载
    log_info "执行命令: $python_cmd"
    if eval "$python_cmd"; then
        log_success "数据下载完成"
        return 0
    else
        log_error "数据下载失败"
        return 1
    fi
}

# 显示结果统计
show_results() {
    log_info "下载结果统计:"
    
    # 统计下载的文件
    local total_files=0
    local success_files=0
    
    for ticker in $(echo "$TICKERS" | tr ',' ' '); do
        ticker=$(echo "$ticker" | tr -d ' ')
        local file_path="$OUTDIR/${ticker}.parquet"
        
        total_files=$((total_files + 1))
        if [[ -f "$file_path" ]]; then
            success_files=$((success_files + 1))
            local file_size=$(du -h "$file_path" | cut -f1)
            log_success "  $ticker: $file_size"
        else
            log_error "  $ticker: 下载失败"
        fi
    done
    
    log_info "总计: $success_files/$total_files 成功"
    
    # 显示元数据文件
    local metadata_file="$OUTDIR/../_metadata.json"
    if [[ -f "$metadata_file" ]]; then
        log_info "元数据文件: $metadata_file"
    fi
}

# 主函数
main() {
    log_info "=== 数据下载脚本 ==="
    
    # 解析参数
    parse_args "$@"
    
    # 验证参数
    validate_args
    
    # 检查依赖
    check_dependencies
    
    # 设置输出目录
    setup_output_dir
    
    # 执行下载
    if run_download; then
        show_results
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
