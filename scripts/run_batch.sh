#!/bin/bash
# 批量回测脚本
# 用法: ./run_batch.sh [--config config/batch.yml] [--job job_name] [--parallel N]

set -e  # 遇到错误立即退出

# 默认参数
CONFIG_FILE="config/batch.yml"
JOB_NAME=""
MAX_PARALLEL=4
VERBOSE=false
DRY_RUN=false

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
批量回测脚本

用法:
    $0 [选项]

选项:
    --config FILE         配置文件路径 (默认: config/batch.yml)
    --job NAME            指定要执行的任务名称
    --parallel N          最大并行任务数 (默认: 4)
    --dry-run             仅显示将要执行的任务，不实际运行
    --verbose             详细输出
    --help                显示此帮助信息

示例:
    # 运行所有批量任务
    $0
    
    # 运行指定任务
    $0 --job basic_strategy_comparison
    
    # 使用自定义配置
    $0 --config config/custom_batch.yml
    
    # 干运行模式
    $0 --dry-run

注意事项:
    - 需要安装yq工具来解析YAML配置文件
    - 支持并行执行多个回测任务
    - 结果会保存在results/batch/目录下
EOF
}

# 检查依赖
check_dependencies() {
    log_info "检查依赖..."
    
    # 检查yq工具
    if ! command -v yq &> /dev/null; then
        log_error "未找到yq工具，请先安装: https://github.com/mikefarah/yq"
        log_info "Windows: choco install yq"
        log_info "macOS: brew install yq"
        log_info "Linux: wget https://github.com/mikefarah/yq/releases/latest/download/yq_linux_amd64 -O /usr/local/bin/yq && chmod +x /usr/local/bin/yq"
        exit 1
    fi
    
    # 检查Python
    if ! command -v python3 &> /dev/null; then
        log_error "未找到python3"
        exit 1
    fi
    
    # 检查回测脚本
    if [[ ! -f "scripts/run_strategy.sh" ]]; then
        log_error "未找到回测脚本: scripts/run_strategy.sh"
        exit 1
    fi
    
    log_success "依赖检查完成"
}

# 解析YAML配置
parse_config() {
    if [[ ! -f "$CONFIG_FILE" ]]; then
        log_error "配置文件不存在: $CONFIG_FILE"
        exit 1
    fi
    
    log_info "加载配置文件: $CONFIG_FILE"
    
    # 获取全局配置
    GLOBAL_DATA_DIR=$(yq eval '.global_config.data_dir' "$CONFIG_FILE")
    GLOBAL_START_DATE=$(yq eval '.global_config.start_date' "$CONFIG_FILE")
    GLOBAL_END_DATE=$(yq eval '.global_config.end_date' "$CONFIG_FILE")
    GLOBAL_INITIAL_CAPITAL=$(yq eval '.global_config.initial_capital' "$CONFIG_FILE")
    GLOBAL_COMMISSION=$(yq eval '.global_config.commission' "$CONFIG_FILE")
    GLOBAL_SLIPPAGE=$(yq eval '.global_config.slippage' "$CONFIG_FILE")
    GLOBAL_MAX_POSITIONS=$(yq eval '.global_config.max_positions' "$CONFIG_FILE")
    GLOBAL_RISK_FREE_RATE=$(yq eval '.global_config.risk_free_rate' "$CONFIG_FILE")
    
    # 获取输出配置
    OUTPUT_BASE_DIR=$(yq eval '.output_config.base_dir' "$CONFIG_FILE")
    
    log_info "全局配置加载完成"
}

# 生成任务列表
generate_tasks() {
    local tasks_file="/tmp/batch_tasks_$$.txt"
    > "$tasks_file"
    
    if [[ -n "$JOB_NAME" ]]; then
        # 运行指定任务
        generate_specific_job_tasks "$JOB_NAME" "$tasks_file"
    else
        # 运行所有任务
        generate_all_job_tasks "$tasks_file"
    fi
    
    echo "$tasks_file"
}

# 生成指定任务的任务列表
generate_specific_job_tasks() {
    local job_name="$1"
    local tasks_file="$2"
    
    log_info "生成任务: $job_name"
    
    # 检查任务是否存在
    if ! yq eval ".batch_jobs[] | select(.name == \"$job_name\")" "$CONFIG_FILE" > /dev/null; then
        log_error "任务不存在: $job_name"
        exit 1
    fi
    
    # 获取任务配置
    local strategies=$(yq eval ".batch_jobs[] | select(.name == \"$job_name\") | .strategies[]?" "$CONFIG_FILE" 2>/dev/null || echo "")
    local datasets=$(yq eval ".batch_jobs[] | select(.name == \"$job_name\") | .datasets[]?" "$CONFIG_FILE" 2>/dev/null || echo "")
    local time_ranges=$(yq eval ".batch_jobs[] | select(.name == \"$job_name\") | .time_ranges[]?" "$CONFIG_FILE" 2>/dev/null || echo "")
    local parameter_scans=$(yq eval ".batch_jobs[] | select(.name == \"$job_name\") | .parameter_scans[]?" "$CONFIG_FILE" 2>/dev/null || echo "")
    
    # 生成策略任务
    if [[ -n "$strategies" ]]; then
        for strategy in $strategies; do
            for dataset in $datasets; do
                for time_range in $time_ranges; do
                    generate_strategy_task "$strategy" "$dataset" "$time_range" "$tasks_file"
                done
            done
        done
    fi
    
    # 生成参数扫描任务
    if [[ -n "$parameter_scans" ]]; then
        for scan in $parameter_scans; do
            for dataset in $datasets; do
                for time_range in $time_ranges; do
                    generate_parameter_scan_tasks "$scan" "$dataset" "$time_range" "$tasks_file"
                done
            done
        done
    fi
}

# 生成所有任务的任务列表
generate_all_job_tasks() {
    local tasks_file="$1"
    
    log_info "生成所有批量任务"
    
    # 获取所有任务名称
    local job_names=$(yq eval '.batch_jobs[].name' "$CONFIG_FILE")
    
    for job_name in $job_names; do
        generate_specific_job_tasks "$job_name" "$tasks_file"
    done
}

# 生成策略任务
generate_strategy_task() {
    local strategy_name="$1"
    local dataset_name="$2"
    local time_range_name="$3"
    local tasks_file="$4"
    
    # 获取策略配置
    local strategy_file=$(yq eval ".strategies[] | select(.name == \"$strategy_name\") | .file" "$CONFIG_FILE")
    local strategy_params=$(yq eval ".strategies[] | select(.name == \"$strategy_name\") | .params" "$CONFIG_FILE")
    
    # 获取数据集配置
    local dataset_tickers=$(yq eval ".datasets[] | select(.name == \"$dataset_name\") | .tickers[]" "$CONFIG_FILE" | tr '\n' ',' | sed 's/,$//')
    
    # 获取时间范围配置
    local start_date=$(yq eval ".time_ranges[] | select(.name == \"$time_range_name\") | .start_date" "$CONFIG_FILE")
    local end_date=$(yq eval ".time_ranges[] | select(.name == \"$time_range_name\") | .end_date" "$CONFIG_FILE")
    
    # 生成任务ID
    local task_id="${strategy_name}_${dataset_name}_${time_range_name}"
    local result_dir="$OUTPUT_BASE_DIR/$task_id"
    
    # 构建回测命令
    local cmd="scripts/run_strategy.sh"
    cmd="$cmd --strategy $strategy_file"
    cmd="$cmd --data $GLOBAL_DATA_DIR"
    cmd="$cmd --start $start_date"
    cmd="$cmd --end $end_date"
    cmd="$cmd --save $result_dir"
    cmd="$cmd --initial-capital $GLOBAL_INITIAL_CAPITAL"
    cmd="$cmd --commission $GLOBAL_COMMISSION"
    cmd="$cmd --slippage $GLOBAL_SLIPPAGE"
    cmd="$cmd --max-positions $GLOBAL_MAX_POSITIONS"
    cmd="$cmd --risk-free-rate $GLOBAL_RISK_FREE_RATE"
    
    # 添加策略参数
    if [[ "$strategy_params" != "null" && -n "$strategy_params" ]]; then
        local param_pairs=$(echo "$strategy_params" | yq eval 'to_entries | .[] | "\(.key)=\(.value)"' -)
        for param in $param_pairs; do
            cmd="$cmd --param $param"
        done
    fi
    
    # 保存任务
    echo "$task_id|$cmd|$strategy_name|$dataset_name|$time_range_name" >> "$tasks_file"
}

# 生成参数扫描任务
generate_parameter_scan_tasks() {
    local scan_name="$1"
    local dataset_name="$2"
    local time_range_name="$3"
    local tasks_file="$4"
    
    log_info "生成参数扫描任务: $scan_name"
    
    # 获取扫描配置
    local base_strategy=$(yq eval ".parameter_scans[] | select(.name == \"$scan_name\") | .base_strategy" "$CONFIG_FILE")
    local parameters=$(yq eval ".parameter_scans[] | select(.name == \"$scan_name\") | .parameters" "$CONFIG_FILE")
    
    # 这里需要实现参数组合生成逻辑
    # 为了简化，我们生成一些示例组合
    local param_combinations=(
        "short_window=10,long_window=30"
        "short_window=20,long_window=50"
        "short_window=5,long_window=20"
    )
    
    for combo in "${param_combinations[@]}"; do
        local task_id="${scan_name}_${dataset_name}_${time_range_name}_${combo//,/_}"
        local result_dir="$OUTPUT_BASE_DIR/$task_id"
        
        # 构建回测命令
        local cmd="scripts/run_strategy.sh"
        cmd="$cmd --strategy $base_strategy"
        cmd="$cmd --data $GLOBAL_DATA_DIR"
        cmd="$cmd --start $start_date"
        cmd="$cmd --end $end_date"
        cmd="$cmd --save $result_dir"
        cmd="$cmd --initial-capital $GLOBAL_INITIAL_CAPITAL"
        cmd="$cmd --commission $GLOBAL_COMMISSION"
        cmd="$cmd --slippage $GLOBAL_SLIPPAGE"
        cmd="$cmd --max-positions $GLOBAL_MAX_POSITIONS"
        cmd="$cmd --risk-free-rate $GLOBAL_RISK_FREE_RATE"
        
        # 添加参数组合
        IFS=',' read -ra PARAMS <<< "$combo"
        for param in "${PARAMS[@]}"; do
            cmd="$cmd --param $param"
        done
        
        # 保存任务
        echo "$task_id|$cmd|$scan_name|$dataset_name|$time_range_name" >> "$tasks_file"
    done
}

# 显示任务列表
show_tasks() {
    local tasks_file="$1"
    
    log_info "任务列表:"
    echo "任务ID | 策略 | 数据集 | 时间范围"
    echo "-------|------|--------|----------"
    
    while IFS='|' read -r task_id cmd strategy dataset time_range; do
        echo "$task_id | $strategy | $dataset | $time_range"
    done < "$tasks_file"
    
    local task_count=$(wc -l < "$tasks_file")
    log_info "总共 $task_count 个任务"
}

# 执行任务
execute_task() {
    local task_id="$1"
    local cmd="$2"
    local strategy="$3"
    local dataset="$4"
    local time_range="$5"
    
    log_info "执行任务: $task_id"
    
    if [[ "$DRY_RUN" == "true" ]]; then
        log_info "干运行模式: $cmd"
        return 0
    fi
    
    # 执行回测命令
    local start_time=$(date +%s)
    
    if eval "$cmd"; then
        local end_time=$(date +%s)
        local duration=$((end_time - start_time))
        log_success "任务完成: $task_id (耗时: ${duration}s)"
        return 0
    else
        log_error "任务失败: $task_id"
        return 1
    fi
}

# 并行执行任务
execute_tasks_parallel() {
    local tasks_file="$1"
    local max_parallel="$2"
    
    log_info "开始并行执行任务 (最大并行数: $max_parallel)"
    
    # 创建任务队列
    local task_queue=()
    while IFS='|' read -r task_id cmd strategy dataset time_range; do
        task_queue+=("$task_id|$cmd|$strategy|$dataset|$time_range")
    done < "$tasks_file"
    
    local total_tasks=${#task_queue[@]}
    local completed=0
    local failed=0
    local running=0
    
    # 执行任务
    for task_info in "${task_queue[@]}"; do
        # 等待有空闲槽位
        while [[ $running -ge $max_parallel ]]; do
            wait -n  # 等待任意一个后台任务完成
            running=$((running - 1))
            completed=$((completed + 1))
        done
        
        # 启动新任务
        IFS='|' read -r task_id cmd strategy dataset time_range <<< "$task_info"
        execute_task "$task_id" "$cmd" "$strategy" "$dataset" "$time_range" &
        running=$((running + 1))
        
        log_info "进度: $((completed + running))/$total_tasks"
    done
    
    # 等待所有任务完成
    wait
    completed=$((completed + running))
    
    log_info "所有任务执行完成: $completed/$total_tasks"
}

# 生成汇总报告
generate_summary_report() {
    local tasks_file="$1"
    local summary_file="$OUTPUT_BASE_DIR/summary_report.html"
    
    log_info "生成汇总报告: $summary_file"
    
    # 创建汇总报告目录
    mkdir -p "$OUTPUT_BASE_DIR"
    
    # 生成HTML报告
    cat > "$summary_file" << EOF
<!DOCTYPE html>
<html>
<head>
    <title>批量回测汇总报告</title>
    <style>
        body { font-family: Arial, sans-serif; margin: 40px; }
        .header { background-color: #f0f0f0; padding: 20px; border-radius: 5px; }
        .summary { margin: 20px 0; }
        .task-list { margin-top: 30px; }
        table { width: 100%; border-collapse: collapse; }
        th, td { border: 1px solid #ddd; padding: 8px; text-align: left; }
        th { background-color: #f2f2f2; }
    </style>
</head>
<body>
    <div class="header">
        <h1>批量回测汇总报告</h1>
        <p><strong>生成时间:</strong> $(date)</p>
        <p><strong>配置文件:</strong> $CONFIG_FILE</p>
    </div>
    
    <div class="summary">
        <h2>执行摘要</h2>
        <p>总任务数: $(wc -l < "$tasks_file")</p>
        <p>执行时间: $(date)</p>
    </div>
    
    <div class="task-list">
        <h2>任务列表</h2>
        <table>
            <tr>
                <th>任务ID</th>
                <th>策略</th>
                <th>数据集</th>
                <th>时间范围</th>
                <th>状态</th>
                <th>报告链接</th>
            </tr>
EOF
    
    # 添加任务行
    while IFS='|' read -r task_id cmd strategy dataset time_range; do
        local result_dir="$OUTPUT_BASE_DIR/$task_id"
        local report_file="$result_dir/report.html"
        
        if [[ -f "$report_file" ]]; then
            local status="完成"
            local report_link="<a href=\"$report_file\">查看报告</a>"
        else
            local status="失败"
            local report_link="-"
        fi
        
        cat >> "$summary_file" << EOF
            <tr>
                <td>$task_id</td>
                <td>$strategy</td>
                <td>$dataset</td>
                <td>$time_range</td>
                <td>$status</td>
                <td>$report_link</td>
            </tr>
EOF
    done < "$tasks_file"
    
    cat >> "$summary_file" << EOF
        </table>
    </div>
</body>
</html>
EOF
    
    log_success "汇总报告已生成: $summary_file"
}

# 解析命令行参数
parse_args() {
    while [[ $# -gt 0 ]]; do
        case $1 in
            --config)
                CONFIG_FILE="$2"
                shift 2
                ;;
            --job)
                JOB_NAME="$2"
                shift 2
                ;;
            --parallel)
                MAX_PARALLEL="$2"
                shift 2
                ;;
            --dry-run)
                DRY_RUN=true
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

# 主函数
main() {
    log_info "=== 批量回测脚本 ==="
    
    # 解析参数
    parse_args "$@"
    
    # 检查依赖
    check_dependencies
    
    # 解析配置
    parse_config
    
    # 生成任务列表
    local tasks_file=$(generate_tasks)
    
    # 显示任务列表
    show_tasks "$tasks_file"
    
    if [[ "$DRY_RUN" == "true" ]]; then
        log_info "干运行模式，不执行实际任务"
        rm -f "$tasks_file"
        exit 0
    fi
    
    # 执行任务
    execute_tasks_parallel "$tasks_file" "$MAX_PARALLEL"
    
    # 生成汇总报告
    generate_summary_report "$tasks_file"
    
    # 清理临时文件
    rm -f "$tasks_file"
    
    log_success "批量回测完成"
}

# 脚本入口
if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    main "$@"
fi
