# Tick数据说明

## 数据来源

本目录用于存储tick级别的股票数据。由于yfinance不提供tick数据，需要使用其他数据源：

### 免费数据源
- **IEX Cloud**: 提供实时和历史tick数据，有免费额度
- **Alpha Vantage**: 提供实时数据API
- **Finnhub**: 提供实时数据，有免费额度

### 付费数据源
- **Bloomberg Terminal**: 企业级数据源
- **Refinitiv (原Thomson Reuters)**: 专业金融数据
- **Quandl**: 高质量历史数据
- **Polygon.io**: 实时和历史数据

## 数据格式

### 标准格式
```csv
timestamp,symbol,price,size,exchange,conditions
2024-01-01 09:30:00.123,AAPL,150.25,100,NASDAQ,REG
2024-01-01 09:30:00.456,AAPL,150.26,200,NASDAQ,REG
```

### 字段说明
- `timestamp`: 时间戳 (精确到毫秒)
- `symbol`: 股票代码
- `price`: 交易价格
- `size`: 交易数量
- `exchange`: 交易所
- `conditions`: 交易条件

### 存储格式
- **Parquet**: 推荐格式，高效压缩
- **CSV**: 便于查看和调试
- **HDF5**: 适合大规模数据

## 数据获取示例

### 使用IEX Cloud
```python
import requests
import pandas as pd

# 获取AAPL的tick数据
url = "https://cloud.iexapis.com/stable/tops"
params = {
    'symbols': 'AAPL',
    'token': 'your_api_key'
}
response = requests.get(url, params=params)
data = response.json()
```

### 使用Alpha Vantage
```python
from alpha_vantage.timeseries import TimeSeries

ts = TimeSeries(key='your_api_key')
data, meta_data = ts.get_intraday(symbol='AAPL', interval='1min')
```

## 注意事项

1. **数据权限**: 确保有合法的数据使用权限
2. **存储空间**: tick数据量巨大，需要足够的存储空间
3. **处理性能**: 建议使用pandas和numpy进行高效处理
4. **数据质量**: 注意处理异常值和缺失数据
5. **时区处理**: 统一使用UTC时间戳

## 数据清洗

### 常见问题
- 重复记录
- 异常价格
- 缺失时间戳
- 时区不一致

### 清洗步骤
1. 去重
2. 价格异常值检测
3. 时间戳标准化
4. 数据完整性检查

## 使用建议

1. **小规模测试**: 先用少量数据测试策略
2. **数据采样**: 对于大规模回测，考虑数据采样
3. **缓存机制**: 实现数据缓存以提高性能
4. **增量更新**: 支持增量数据更新
