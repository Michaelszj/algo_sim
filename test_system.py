#!/usr/bin/env python3
"""
系统测试脚本
用于验证量化回测系统的基本功能
"""

import sys
import os
import pandas as pd
import numpy as np
from datetime import datetime, timedelta

# 添加项目根目录到Python路径
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

def test_imports():
    """测试模块导入"""
    print("测试模块导入...")
    try:
        from templates.strategy_template import BaseStrategy, MovingAverageStrategy, MeanReversionStrategy
        print("✓ 策略模板导入成功")
        
        import yfinance as yf
        print("✓ yfinance导入成功")
        
        import pandas as pd
        print("✓ pandas导入成功")
        
        return True
    except ImportError as e:
        print(f"✗ 导入失败: {e}")
        return False

def test_data_download():
    """测试数据下载功能"""
    print("\n测试数据下载...")
    try:
        import yfinance as yf
        
        # 下载少量测试数据
        ticker = yf.Ticker("AAPL")
        data = ticker.history(period="5d")
        
        if not data.empty:
            print(f"✓ 成功下载AAPL数据: {len(data)} 行")
            
            # 保存测试数据
            os.makedirs("data/daily", exist_ok=True)
            data.to_parquet("data/daily/AAPL_test.parquet")
            print("✓ 测试数据保存成功")
            return True
        else:
            print("✗ 下载的数据为空")
            return False
            
    except Exception as e:
        print(f"✗ 数据下载失败: {e}")
        return False

def test_strategy_creation():
    """测试策略创建"""
    print("\n测试策略创建...")
    try:
        from templates.strategy_template import MovingAverageStrategy, MeanReversionStrategy
        
        # 创建移动平均策略
        ma_strategy = MovingAverageStrategy(short_window=5, long_window=20)
        print(f"✓ 移动平均策略创建成功: {ma_strategy.name}")
        
        # 创建均值回归策略
        mr_strategy = MeanReversionStrategy(lookback_window=10, entry_threshold=1.5)
        print(f"✓ 均值回归策略创建成功: {mr_strategy.name}")
        
        return True
    except Exception as e:
        print(f"✗ 策略创建失败: {e}")
        return False

def test_simple_backtest():
    """测试简单回测"""
    print("\n测试简单回测...")
    try:
        from templates.strategy_template import MovingAverageStrategy
        
        # 创建测试数据
        dates = pd.date_range(start='2020-01-01', end='2020-01-31', freq='D')
        np.random.seed(42)
        
        # 生成模拟价格数据
        prices = 100 + np.cumsum(np.random.randn(len(dates)) * 0.5)
        volumes = np.random.randint(1000, 10000, len(dates))
        
        test_data = pd.DataFrame({
            'Open': prices * 0.99,
            'High': prices * 1.01,
            'Low': prices * 0.98,
            'Close': prices,
            'Volume': volumes
        }, index=dates)
        
        # 创建策略
        strategy = MovingAverageStrategy(short_window=5, long_window=15)
        
        # 运行回测
        strategy.on_start({'TEST': test_data}, 10000)
        
        for date in dates:
            current_data = {'TEST': test_data[test_data.index <= date]}
            strategy.on_bar(current_data, date)
        
        strategy.on_end({'TEST': test_data})
        
        print(f"✓ 回测完成，最终价值: ${strategy.portfolio_value:.2f}")
        print(f"✓ 交易次数: {len(strategy.trades)}")
        
        return True
    except Exception as e:
        print(f"✗ 回测失败: {e}")
        return False

def test_file_structure():
    """测试文件结构"""
    print("\n测试文件结构...")
    
    required_dirs = [
        'data', 'data/daily', 'data/minute', 'data/tick',
        'strategies', 'scripts', 'config', 'templates',
        'results', 'logs', 'notebooks'
    ]
    
    required_files = [
        'templates/strategy_template.py',
        'scripts/fetch_yf.py',
        'scripts/fetch_data.sh',
        'scripts/run_strategy.sh',
        'config/universe.yml',
        'config/batch.yml',
        'README.md',
        'requirements.txt'
    ]
    
    all_good = True
    
    for dir_path in required_dirs:
        if os.path.exists(dir_path):
            print(f"✓ 目录存在: {dir_path}")
        else:
            print(f"✗ 目录缺失: {dir_path}")
            all_good = False
    
    for file_path in required_files:
        if os.path.exists(file_path):
            print(f"✓ 文件存在: {file_path}")
        else:
            print(f"✗ 文件缺失: {file_path}")
            all_good = False
    
    return all_good

def main():
    """主测试函数"""
    print("=== 量化回测系统测试 ===\n")
    
    tests = [
        ("文件结构", test_file_structure),
        ("模块导入", test_imports),
        ("策略创建", test_strategy_creation),
        ("数据下载", test_data_download),
        ("简单回测", test_simple_backtest),
    ]
    
    results = []
    
    for test_name, test_func in tests:
        print(f"\n{'='*50}")
        print(f"测试: {test_name}")
        print('='*50)
        
        try:
            result = test_func()
            results.append((test_name, result))
        except Exception as e:
            print(f"✗ 测试异常: {e}")
            results.append((test_name, False))
    
    # 输出测试结果汇总
    print(f"\n{'='*50}")
    print("测试结果汇总")
    print('='*50)
    
    passed = 0
    total = len(results)
    
    for test_name, result in results:
        status = "✓ 通过" if result else "✗ 失败"
        print(f"{test_name}: {status}")
        if result:
            passed += 1
    
    print(f"\n总计: {passed}/{total} 测试通过")
    
    if passed == total:
        print("\n🎉 所有测试通过！系统运行正常。")
        return 0
    else:
        print(f"\n⚠️  有 {total - passed} 个测试失败，请检查系统配置。")
        return 1

if __name__ == "__main__":
    sys.exit(main())
