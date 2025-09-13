# 量化回测系统 (AlgoSim)

一个完整的量化交易策略开发和回测系统，支持数据下载、策略开发、回测分析和批量测试。

## 🚀 特性

- **统一数据接口**: 支持yfinance等数据源，自动数据清洗和格式标准化
- **标准化策略框架**: 基于BaseStrategy的策略开发模板
- **完整回测引擎**: 支持日线/分钟级回测，包含滑点、手续费等真实交易成本
- **批量回测支持**: 支持多策略、多参数组合的并行回测
- **丰富分析工具**: 自动生成HTML报告、性能指标和可视化图表
- **模块化设计**: 策略与数据访问解耦，便于扩展和维护

## 📁 项目结构

```
algo_sim/
├── data/                    # 数据存储
│   ├── daily/              # 日线数据
│   ├── minute/             # 分钟数据
│   ├── tick/               # tick数据
│   └── _metadata.json      # 数据元信息
├── strategies/             # 策略文件
│   └── strategy_*.py       # 策略实现
├── scripts/                # 脚本文件
│   ├── fetch_data.sh       # 数据下载入口
│   ├── fetch_yf.py         # yfinance数据下载
│   ├── run_strategy.sh     # 单策略回测
│   └── run_batch.sh        # 批量回测
├── config/                 # 配置文件
│   ├── universe.yml        # 标的配置
│   └── batch.yml           # 批量回测配置
├── templates/              # 策略模板
│   └── strategy_template.py # 策略基类和示例
├── results/                # 回测结果
├── logs/                   # 日志文件
└── notebooks/              # 交互式分析
    └── quickstart.ipynb    # 快速入门教程
```

## 🛠️ 环境要求

### Python版本
- Python 3.7+

### 必需依赖包
```bash
pip install pandas numpy matplotlib seaborn pyarrow yfinance backtesting
```

### 可选依赖
```bash
# 用于批量回测配置解析
pip install pyyaml

# 用于Jupyter notebook
pip install jupyter ipykernel

# 用于高级图表
pip install plotly
```

### 系统工具
- **Linux/macOS**: bash, yq (用于YAML解析)
- **Windows**: PowerShell, Git Bash

## 🚀 快速开始

### 1. 克隆项目
```bash
git clone <repository-url>
cd algo_sim
```

### 2. 安装依赖
```bash
pip install -r requirements.txt
```

### 3. 下载数据
```bash
# 下载AAPL和NVDA的日线数据
./scripts/fetch_data.sh --tickers AAPL,NVDA --start 2020-01-01 --end 2024-12-31 --freq daily
```

### 4. 运行快速入门教程
```bash
jupyter notebook notebooks/quickstart.ipynb
```

### 5. 运行单个策略回测
```bash
./scripts/run_strategy.sh \
  --strategy strategies/strategy_mymethod.py \
  --data data/daily \
  --start 2020-01-01 \
  --end 2024-12-31 \
  --save results/my_backtest
```

## 📊 数据管理

### 下载数据
```bash
# 基本用法
./scripts/fetch_data.sh --tickers AAPL,NVDA,MSFT --start 2020-01-01 --end 2024-12-31 --freq daily

# 高级选项
./scripts/fetch_data.sh \
  --tickers AAPL,NVDA \
  --start 2020-01-01 \
  --end 2024-12-31 \
  --freq daily \
  --outdir data/custom \
  --max-workers 5 \
  --verbose
```

### 数据格式
- **存储格式**: Parquet (高效压缩，快速读取)
- **数据清洗**: 自动处理缺失值，使用复权价格
- **元信息**: 记录数据来源、下载时间、数据范围

### 支持的频率
- **daily**: 日线数据 (yfinance支持)
- **minute**: 分钟数据 (yfinance限制7天)
- **tick**: tick数据 (需要付费数据源)

## 🎯 策略开发

### 策略接口
所有策略必须继承`BaseStrategy`并实现以下方法：

```python
from templates.strategy_template import BaseStrategy

class MyStrategy(BaseStrategy):
    def __init__(self, **kwargs):
        super().__init__("MyStrategy", **kwargs)
    
    def on_start(self, data, initial_cash):
        """策略初始化"""
        pass
    
    def on_bar(self, data, current_date):
        """每个时间点的策略逻辑"""
        pass
    
    def on_end(self, data):
        """策略结束清理"""
        pass
```

### 内置策略示例
- **MovingAverageStrategy**: 移动平均策略
- **MeanReversionStrategy**: 均值回归策略

### 交易方法
```python
# 买入股票
self.buy(ticker, shares, price, commission=0.001)

# 卖出股票
self.sell(ticker, shares, price, commission=0.001)

# 获取组合价值
portfolio_value = self.get_portfolio_value(current_prices)
```

## 🔄 回测执行

### 单策略回测
```bash
./scripts/run_strategy.sh \
  --strategy strategies/strategy_mymethod.py \
  --data data/daily \
  --start 2020-01-01 \
  --end 2024-12-31 \
  --save results/outdir \
  --initial-capital 100000 \
  --commission 0.001 \
  --slippage 0.0005
```

### 批量回测
```bash
# 运行所有批量任务
./scripts/run_batch.sh

# 运行指定任务
./scripts/run_batch.sh --job basic_strategy_comparison

# 自定义并行数
./scripts/run_batch.sh --parallel 8
```

### 回测参数
- `--initial-capital`: 初始资金 (默认: 100000)
- `--commission`: 手续费率 (默认: 0.001)
- `--slippage`: 滑点率 (默认: 0.0005)
- `--max-positions`: 最大持仓数 (默认: 10)
- `--risk-free-rate`: 无风险利率 (默认: 0.02)

## 📈 结果分析

### 自动生成的报告
- **HTML报告**: 包含净值曲线、回撤分析、交易统计
- **JSON数据**: 机器可读的性能指标
- **CSV文件**: 详细的交易记录

### 性能指标
- 总收益率 / 年化收益率
- 年化波动率
- 夏普比率
- 最大回撤
- 胜率
- 交易次数统计

### 可视化图表
- 净值曲线
- 回撤曲线
- 月度收益分布
- 交易分布饼图

## 🎛️ 配置管理

### 标的配置 (config/universe.yml)
```yaml
internet_ai_platforms:
  - ticker: NVDA
    name: "NVIDIA Corporation"
    market: "NASDAQ"
    # ... 其他配置

semiconductor_hardware:
  - ticker: AMD
    name: "Advanced Micro Devices Inc."
    # ... 其他配置
```

### 批量回测配置 (config/batch.yml)
```yaml
strategies:
  - name: "moving_average_20_50"
    file: "strategies/strategy_moving_average.py"
    params:
      short_window: 20
      long_window: 50

batch_jobs:
  - name: "basic_strategy_comparison"
    strategies: ["moving_average_20_50", "mean_reversion_20_2"]
    datasets: ["mixed"]
    time_ranges: ["recent_2y"]
```

## 🔧 高级功能

### 参数扫描
支持策略参数的网格搜索和优化：
```yaml
parameter_scans:
  moving_average_scan:
    base_strategy: "strategies/strategy_moving_average.py"
    parameters:
      short_window: [5, 10, 15, 20, 25]
      long_window: [30, 40, 50, 60, 70]
    constraints:
      - "long_window > short_window"
```

### 多市场测试
支持不同市场环境下的策略表现分析：
- 牛市期间
- 熊市期间
- 震荡市场

### 数据源扩展
系统设计支持多种数据源：
- yfinance (免费)
- Alpha Vantage (付费)
- Bloomberg (企业级)
- 自定义数据源

## 🐛 故障排除

### 常见问题

1. **数据下载失败**
   ```bash
   # 检查网络连接
   ping finance.yahoo.com
   
   # 减少并发数
   ./scripts/fetch_data.sh --max-workers 1
   ```

2. **策略导入错误**
   ```python
   # 确保策略文件在strategies/目录下
   # 确保策略类继承自BaseStrategy
   ```

3. **回测脚本权限问题**
   ```bash
   # Linux/macOS
   chmod +x scripts/*.sh
   
   # Windows
   # 使用Git Bash或WSL
   ```

### 日志文件
- 回测日志: `logs/backtest_*.log`
- 数据下载日志: `logs/download_*.log`
- 系统日志: `logs/system.log`

## 🤝 贡献指南

1. Fork 项目
2. 创建特性分支 (`git checkout -b feature/AmazingFeature`)
3. 提交更改 (`git commit -m 'Add some AmazingFeature'`)
4. 推送到分支 (`git push origin feature/AmazingFeature`)
5. 打开 Pull Request

## 📄 许可证

本项目采用 MIT 许可证 - 查看 [LICENSE](LICENSE) 文件了解详情。

## 🙏 致谢

- [yfinance](https://github.com/ranaroussi/yfinance) - 免费股票数据
- [backtesting](https://github.com/kernc/backtesting.py) - 回测框架
- [pandas](https://pandas.pydata.org/) - 数据处理
- [matplotlib](https://matplotlib.org/) - 数据可视化

## 📞 支持

如有问题或建议，请：
1. 查看 [Issues](https://github.com/your-repo/issues)
2. 创建新的 Issue
3. 联系维护者

---

**注意**: 本系统仅用于教育和研究目的，不构成投资建议。实际交易请谨慎评估风险。
