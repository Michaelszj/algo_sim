#!/usr/bin/env python3
"""
数据下载脚本 - 使用yfinance下载股票数据
支持日线和分钟级数据下载，保存为parquet格式
"""

import argparse
import json
import logging
import os
import sys
import time
from datetime import datetime, timedelta
from pathlib import Path
from typing import Dict, List, Optional

import pandas as pd
import yfinance as yf
from concurrent.futures import ThreadPoolExecutor, as_completed
import threading

# 设置日志
logging.basicConfig(
    level=logging.INFO,
    format='%(asctime)s - %(levelname)s - %(message)s'
)
logger = logging.getLogger(__name__)

# 线程锁用于保护元数据文件写入
metadata_lock = threading.Lock()


class DataDownloader:
    """数据下载器类"""
    
    def __init__(self, output_dir: str, max_workers: int = 3):
        self.output_dir = Path(output_dir)
        self.max_workers = max_workers
        self.metadata_file = self.output_dir.parent / "_metadata.json"
        self.metadata = self._load_metadata()
        
    def _load_metadata(self) -> Dict:
        """加载元数据文件"""
        if self.metadata_file.exists():
            try:
                with open(self.metadata_file, 'r', encoding='utf-8') as f:
                    return json.load(f)
            except Exception as e:
                logger.warning(f"无法加载元数据文件: {e}")
        return {}
    
    def _save_metadata(self):
        """保存元数据文件"""
        with metadata_lock:
            try:
                with open(self.metadata_file, 'w', encoding='utf-8') as f:
                    json.dump(self.metadata, f, indent=2, ensure_ascii=False)
            except Exception as e:
                logger.error(f"保存元数据文件失败: {e}")
    
    def _download_single_ticker(self, ticker: str, start_date: str, end_date: str, 
                              freq: str, retry_count: int = 3) -> bool:
        """下载单个ticker的数据"""
        output_file = self.output_dir / f"{ticker}.parquet"
        
        # 检查文件是否已存在且是最新的
        if output_file.exists():
            last_download = self.metadata.get(ticker, {}).get('last_download')
            if last_download:
                last_download_date = datetime.fromisoformat(last_download)
                if last_download_date.date() >= datetime.now().date():
                    logger.info(f"{ticker} 数据已是最新，跳过下载")
                    return True
        
        logger.info(f"开始下载 {ticker} 数据 ({freq})")
        
        for attempt in range(retry_count):
            try:
                # 创建临时文件
                temp_file = output_file.with_suffix('.tmp')
                
                # 下载数据
                ticker_obj = yf.Ticker(ticker)
                
                if freq == 'daily':
                    data = ticker_obj.history(start=start_date, end=end_date, interval='1d')
                elif freq == 'minute':
                    # yfinance分钟数据限制为7天
                    data = ticker_obj.history(start=start_date, end=end_date, interval='1m')
                else:
                    logger.error(f"不支持的数据频率: {freq}")
                    return False
                
                if data.empty:
                    logger.warning(f"{ticker} 没有数据")
                    return False
                
                # 数据清洗和处理
                data = self._clean_data(data, ticker)
                
                # 保存到临时文件
                data.to_parquet(temp_file, compression='snappy')
                
                # 原子替换
                temp_file.replace(output_file)
                
                # 更新元数据
                self.metadata[ticker] = {
                    'last_download': datetime.now().isoformat(),
                    'data_source': 'yfinance',
                    'frequency': freq,
                    'start_date': start_date,
                    'end_date': end_date,
                    'rows': len(data),
                    'columns': list(data.columns)
                }
                
                logger.info(f"{ticker} 数据下载完成，共 {len(data)} 行")
                return True
                
            except Exception as e:
                logger.warning(f"{ticker} 下载失败 (尝试 {attempt + 1}/{retry_count}): {e}")
                if attempt < retry_count - 1:
                    time.sleep(2 ** attempt)  # 指数退避
                else:
                    logger.error(f"{ticker} 下载最终失败")
                    return False
        
        return False
    
    def _clean_data(self, data: pd.DataFrame, ticker: str) -> pd.DataFrame:
        """数据清洗"""
        # 移除空值
        data = data.dropna()
        
        # 确保索引是datetime
        if not isinstance(data.index, pd.DatetimeIndex):
            data.index = pd.to_datetime(data.index)
        
        # 使用Adj Close作为复权收盘价
        if 'Adj Close' in data.columns:
            data['Close'] = data['Adj Close']
        
        # 补齐缺失的时间戳（仅对日线数据）
        if len(data) > 1 and (data.index[1] - data.index[0]).days >= 1:
            # 这是日线数据，补齐交易日
            full_range = pd.date_range(start=data.index.min(), end=data.index.max(), freq='D')
            data = data.reindex(full_range)
            # 前向填充缺失值
            data = data.fillna(method='ffill')
        
        # 添加元信息列
        data['ticker'] = ticker
        data['data_source'] = 'yfinance'
        data['download_time'] = datetime.now()
        
        return data
    
    def download_tickers(self, tickers: List[str], start_date: str, end_date: str, 
                        freq: str) -> Dict[str, bool]:
        """批量下载多个ticker的数据"""
        results = {}
        
        logger.info(f"开始下载 {len(tickers)} 个ticker的{freq}数据")
        logger.info(f"时间范围: {start_date} 到 {end_date}")
        logger.info(f"输出目录: {self.output_dir}")
        
        # 使用线程池并发下载
        with ThreadPoolExecutor(max_workers=self.max_workers) as executor:
            # 提交所有任务
            future_to_ticker = {
                executor.submit(self._download_single_ticker, ticker, start_date, end_date, freq): ticker
                for ticker in tickers
            }
            
            # 收集结果
            for future in as_completed(future_to_ticker):
                ticker = future_to_ticker[future]
                try:
                    success = future.result()
                    results[ticker] = success
                except Exception as e:
                    logger.error(f"{ticker} 下载异常: {e}")
                    results[ticker] = False
        
        # 保存元数据
        self._save_metadata()
        
        # 输出结果统计
        success_count = sum(results.values())
        logger.info(f"下载完成: {success_count}/{len(tickers)} 成功")
        
        return results


def main():
    """主函数"""
    parser = argparse.ArgumentParser(description='使用yfinance下载股票数据')
    parser.add_argument('--tickers', required=True, help='逗号分隔的ticker列表')
    parser.add_argument('--start', required=True, help='开始日期 (YYYY-MM-DD)')
    parser.add_argument('--end', required=True, help='结束日期 (YYYY-MM-DD)')
    parser.add_argument('--freq', choices=['daily', 'minute'], required=True, 
                       help='数据频率')
    parser.add_argument('--outdir', help='输出目录 (默认为 data/<freq>)')
    parser.add_argument('--max-workers', type=int, default=3, 
                       help='最大并发数 (默认3)')
    
    args = parser.parse_args()
    
    # 解析tickers
    tickers = [t.strip().upper() for t in args.tickers.split(',')]
    
    # 设置输出目录
    if args.outdir:
        output_dir = Path(args.outdir)
    else:
        output_dir = Path(f"data/{args.freq}")
    
    # 创建输出目录
    output_dir.mkdir(parents=True, exist_ok=True)
    
    # 验证日期格式
    try:
        datetime.strptime(args.start, '%Y-%m-%d')
        datetime.strptime(args.end, '%Y-%m-%d')
    except ValueError:
        logger.error("日期格式错误，请使用 YYYY-MM-DD 格式")
        sys.exit(1)
    
    # 创建下载器并开始下载
    downloader = DataDownloader(str(output_dir), args.max_workers)
    results = downloader.download_tickers(tickers, args.start, args.end, args.freq)
    
    # 输出失败列表
    failed_tickers = [ticker for ticker, success in results.items() if not success]
    if failed_tickers:
        logger.warning(f"以下ticker下载失败: {', '.join(failed_tickers)}")
    
    return 0 if all(results.values()) else 1


if __name__ == '__main__':
    sys.exit(main())
