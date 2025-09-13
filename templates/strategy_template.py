"""
策略模板 - 量化交易策略接口规范
所有策略都应该继承自BaseStrategy并实现必要的方法
"""

import pandas as pd
import numpy as np
from abc import ABC, abstractmethod
from typing import Dict, List, Optional, Any
from datetime import datetime
import logging

logger = logging.getLogger(__name__)


class BaseStrategy(ABC):
    """策略基类 - 定义所有策略必须实现的接口"""
    
    def __init__(self, name: str, **kwargs):
        """
        初始化策略
        
        Args:
            name: 策略名称
            **kwargs: 策略参数
        """
        self.name = name
        self.params = kwargs
        self.positions = {}  # 当前持仓 {ticker: shares}
        self.cash = 0.0      # 现金
        self.portfolio_value = 0.0  # 总资产
        self.trades = []     # 交易记录
        self.performance_metrics = {}  # 性能指标
        
        # 策略状态
        self.is_initialized = False
        self.current_date = None
        self.data_cache = {}  # 数据缓存
        
        logger.info(f"策略 {self.name} 初始化完成")
    
    @abstractmethod
    def on_start(self, data: Dict[str, pd.DataFrame], initial_cash: float = 100000.0):
        """
        策略开始时的初始化
        
        Args:
            data: 数据字典 {ticker: DataFrame}
            initial_cash: 初始资金
        """
        pass
    
    @abstractmethod
    def on_bar(self, data: Dict[str, pd.DataFrame], current_date: datetime):
        """
        每个时间点的策略逻辑
        
        Args:
            data: 当前可用的数据 {ticker: DataFrame}
            current_date: 当前日期
        """
        pass
    
    @abstractmethod
    def on_end(self, data: Dict[str, pd.DataFrame]):
        """
        策略结束时的清理工作
        
        Args:
            data: 完整的数据 {ticker: DataFrame}
        """
        pass
    
    def buy(self, ticker: str, shares: int, price: float, commission: float = 0.001):
        """
        买入股票
        
        Args:
            ticker: 股票代码
            shares: 买入股数
            price: 买入价格
            commission: 手续费率
        """
        cost = shares * price * (1 + commission)
        if cost <= self.cash:
            self.cash -= cost
            self.positions[ticker] = self.positions.get(ticker, 0) + shares
            
            # 记录交易
            trade = {
                'date': self.current_date,
                'ticker': ticker,
                'action': 'BUY',
                'shares': shares,
                'price': price,
                'commission': cost - shares * price,
                'total_cost': cost
            }
            self.trades.append(trade)
            
            logger.info(f"买入 {ticker}: {shares}股 @ {price:.2f}")
        else:
            logger.warning(f"资金不足，无法买入 {ticker}")
    
    def sell(self, ticker: str, shares: int, price: float, commission: float = 0.001):
        """
        卖出股票
        
        Args:
            ticker: 股票代码
            shares: 卖出股数
            price: 卖出价格
            commission: 手续费率
        """
        if ticker in self.positions and self.positions[ticker] >= shares:
            proceeds = shares * price * (1 - commission)
            self.cash += proceeds
            self.positions[ticker] -= shares
            
            if self.positions[ticker] == 0:
                del self.positions[ticker]
            
            # 记录交易
            trade = {
                'date': self.current_date,
                'ticker': ticker,
                'action': 'SELL',
                'shares': shares,
                'price': price,
                'commission': shares * price - proceeds,
                'total_proceeds': proceeds
            }
            self.trades.append(trade)
            
            logger.info(f"卖出 {ticker}: {shares}股 @ {price:.2f}")
        else:
            logger.warning(f"持仓不足，无法卖出 {ticker}")
    
    def get_portfolio_value(self, current_prices: Dict[str, float]) -> float:
        """
        计算当前组合价值
        
        Args:
            current_prices: 当前价格 {ticker: price}
            
        Returns:
            组合总价值
        """
        stock_value = sum(
            self.positions.get(ticker, 0) * price 
            for ticker, price in current_prices.items()
        )
        return self.cash + stock_value
    
    def calculate_metrics(self, data: Dict[str, pd.DataFrame], 
                         risk_free_rate: float = 0.02) -> Dict[str, float]:
        """
        计算策略性能指标
        
        Args:
            data: 数据字典
            risk_free_rate: 无风险利率
            
        Returns:
            性能指标字典
        """
        if not self.trades:
            return {}
        
        # 计算日收益率
        portfolio_values = []
        dates = []
        
        for ticker, df in data.items():
            if ticker in self.positions:
                for date, row in df.iterrows():
                    portfolio_value = self.get_portfolio_value({ticker: row['Close']})
                    portfolio_values.append(portfolio_value)
                    dates.append(date)
        
        if len(portfolio_values) < 2:
            return {}
        
        # 转换为DataFrame并计算收益率
        portfolio_df = pd.DataFrame({
            'date': dates,
            'value': portfolio_values
        }).set_index('date').sort_index()
        
        portfolio_df['returns'] = portfolio_df['value'].pct_change().dropna()
        
        # 计算指标
        total_return = (portfolio_df['value'].iloc[-1] / portfolio_df['value'].iloc[0]) - 1
        annual_return = (1 + total_return) ** (252 / len(portfolio_df)) - 1
        volatility = portfolio_df['returns'].std() * np.sqrt(252)
        sharpe_ratio = (annual_return - risk_free_rate) / volatility if volatility > 0 else 0
        
        # 最大回撤
        cumulative = (1 + portfolio_df['returns']).cumprod()
        running_max = cumulative.expanding().max()
        drawdown = (cumulative - running_max) / running_max
        max_drawdown = drawdown.min()
        
        # 胜率
        win_rate = (portfolio_df['returns'] > 0).mean()
        
        return {
            'total_return': total_return,
            'annual_return': annual_return,
            'volatility': volatility,
            'sharpe_ratio': sharpe_ratio,
            'max_drawdown': max_drawdown,
            'win_rate': win_rate,
            'total_trades': len(self.trades),
            'final_value': portfolio_df['value'].iloc[-1]
        }


class MovingAverageStrategy(BaseStrategy):
    """移动平均策略示例"""
    
    def __init__(self, short_window: int = 20, long_window: int = 50, **kwargs):
        """
        初始化移动平均策略
        
        Args:
            short_window: 短期移动平均窗口
            long_window: 长期移动平均窗口
        """
        super().__init__("MovingAverage", **kwargs)
        self.short_window = short_window
        self.long_window = long_window
        self.price_data = {}
    
    def on_start(self, data: Dict[str, pd.DataFrame], initial_cash: float = 100000.0):
        """策略开始"""
        self.cash = initial_cash
        self.portfolio_value = initial_cash
        
        # 预处理数据，计算移动平均
        for ticker, df in data.items():
            if len(df) >= self.long_window:
                df_copy = df.copy()
                df_copy['MA_short'] = df_copy['Close'].rolling(window=self.short_window).mean()
                df_copy['MA_long'] = df_copy['Close'].rolling(window=self.long_window).mean()
                df_copy['signal'] = np.where(
                    df_copy['MA_short'] > df_copy['MA_long'], 1, 0
                )
                df_copy['position'] = df_copy['signal'].diff()
                self.price_data[ticker] = df_copy
        
        self.is_initialized = True
        logger.info(f"移动平均策略初始化完成，短期窗口: {self.short_window}, 长期窗口: {self.long_window}")
    
    def on_bar(self, data: Dict[str, pd.DataFrame], current_date: datetime):
        """每个时间点的策略逻辑"""
        if not self.is_initialized:
            return
        
        self.current_date = current_date
        
        for ticker, df in data.items():
            if ticker not in self.price_data:
                continue
            
            # 获取当前数据
            current_data = df.loc[df.index <= current_date]
            if len(current_data) < self.long_window:
                continue
            
            # 获取当前价格和信号
            current_price = current_data['Close'].iloc[-1]
            current_signal = current_data['signal'].iloc[-1] if 'signal' in current_data.columns else 0
            prev_signal = current_data['signal'].iloc[-2] if len(current_data) > 1 and 'signal' in current_data.columns else 0
            
            # 交易逻辑
            if current_signal == 1 and prev_signal == 0:  # 金叉，买入
                # 计算买入股数（使用20%的资金）
                available_cash = self.cash * 0.2
                shares = int(available_cash / current_price)
                if shares > 0:
                    self.buy(ticker, shares, current_price)
            
            elif current_signal == 0 and prev_signal == 1:  # 死叉，卖出
                if ticker in self.positions:
                    shares = self.positions[ticker]
                    self.sell(ticker, shares, current_price)
    
    def on_end(self, data: Dict[str, pd.DataFrame]):
        """策略结束"""
        # 计算最终性能指标
        self.performance_metrics = self.calculate_metrics(data)
        
        logger.info("移动平均策略结束")
        logger.info(f"最终组合价值: {self.portfolio_value:.2f}")
        logger.info(f"总交易次数: {len(self.trades)}")


class MeanReversionStrategy(BaseStrategy):
    """均值回归策略示例"""
    
    def __init__(self, lookback_window: int = 20, entry_threshold: float = 2.0, 
                 exit_threshold: float = 0.5, **kwargs):
        """
        初始化均值回归策略
        
        Args:
            lookback_window: 回望窗口
            entry_threshold: 入场阈值（标准差倍数）
            exit_threshold: 出场阈值（标准差倍数）
        """
        super().__init__("MeanReversion", **kwargs)
        self.lookback_window = lookback_window
        self.entry_threshold = entry_threshold
        self.exit_threshold = exit_threshold
        self.price_data = {}
    
    def on_start(self, data: Dict[str, pd.DataFrame], initial_cash: float = 100000.0):
        """策略开始"""
        self.cash = initial_cash
        self.portfolio_value = initial_cash
        
        # 预处理数据
        for ticker, df in data.items():
            if len(df) >= self.lookback_window:
                df_copy = df.copy()
                df_copy['returns'] = df_copy['Close'].pct_change()
                df_copy['rolling_mean'] = df_copy['returns'].rolling(window=self.lookback_window).mean()
                df_copy['rolling_std'] = df_copy['returns'].rolling(window=self.lookback_window).std()
                df_copy['z_score'] = (df_copy['returns'] - df_copy['rolling_mean']) / df_copy['rolling_std']
                self.price_data[ticker] = df_copy
        
        self.is_initialized = True
        logger.info(f"均值回归策略初始化完成，回望窗口: {self.lookback_window}")
    
    def on_bar(self, data: Dict[str, pd.DataFrame], current_date: datetime):
        """每个时间点的策略逻辑"""
        if not self.is_initialized:
            return
        
        self.current_date = current_date
        
        for ticker, df in data.items():
            if ticker not in self.price_data:
                continue
            
            # 获取当前数据
            current_data = df.loc[df.index <= current_date]
            if len(current_data) < self.lookback_window:
                continue
            
            # 获取当前价格和Z分数
            current_price = current_data['Close'].iloc[-1]
            current_z_score = current_data['z_score'].iloc[-1] if 'z_score' in current_data.columns else 0
            
            # 交易逻辑
            if current_z_score < -self.entry_threshold:  # 超卖，买入
                available_cash = self.cash * 0.1  # 使用10%资金
                shares = int(available_cash / current_price)
                if shares > 0:
                    self.buy(ticker, shares, current_price)
            
            elif current_z_score > self.entry_threshold:  # 超买，卖出
                if ticker in self.positions:
                    shares = self.positions[ticker]
                    self.sell(ticker, shares, current_price)
            
            elif abs(current_z_score) < self.exit_threshold:  # 回归均值，平仓
                if ticker in self.positions:
                    shares = self.positions[ticker]
                    self.sell(ticker, shares, current_price)
    
    def on_end(self, data: Dict[str, pd.DataFrame]):
        """策略结束"""
        self.performance_metrics = self.calculate_metrics(data)
        logger.info("均值回归策略结束")


# 策略工厂函数
def create_strategy(strategy_name: str, **params) -> BaseStrategy:
    """
    创建策略实例
    
    Args:
        strategy_name: 策略名称
        **params: 策略参数
        
    Returns:
        策略实例
    """
    strategies = {
        'moving_average': MovingAverageStrategy,
        'mean_reversion': MeanReversionStrategy,
    }
    
    if strategy_name not in strategies:
        raise ValueError(f"未知策略: {strategy_name}")
    
    return strategies[strategy_name](**params)


if __name__ == "__main__":
    # 示例用法
    print("策略模板示例")
    print("可用的策略类型:")
    print("- moving_average: 移动平均策略")
    print("- mean_reversion: 均值回归策略")
