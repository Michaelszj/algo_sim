"""
均值回归策略示例
"""

from templates.strategy_template import MeanReversionStrategy

class MeanReversionExampleStrategy(MeanReversionStrategy):
    """均值回归策略示例"""
    
    def __init__(self):
        super().__init__(
            lookback_window=20,
            entry_threshold=2.0,
            exit_threshold=0.5,
            name="MeanReversion"
        )
    
    def on_start(self, data, initial_cash=100000.0):
        """策略开始时的初始化"""
        super().on_start(data, initial_cash)
        print(f"均值回归策略开始，参数: 回望窗口={self.lookback_window}, 入场阈值={self.entry_threshold}")
    
    def on_bar(self, data, current_date):
        """每个时间点的策略逻辑"""
        super().on_bar(data, current_date)
    
    def on_end(self, data):
        """策略结束时的清理工作"""
        super().on_end(data)
        print("均值回归策略结束")
