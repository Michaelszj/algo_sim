"""
简单移动平均策略示例
"""

from templates.strategy_template import MovingAverageStrategy

class SimpleMAStrategy(MovingAverageStrategy):
    """简单移动平均策略"""
    
    def __init__(self):
        super().__init__(
            short_window=20,
            long_window=50,
            name="SimpleMA"
        )
    
    def on_start(self, data, initial_cash=100000.0):
        """策略开始时的初始化"""
        super().on_start(data, initial_cash)
        print(f"简单移动平均策略开始，参数: 短期={self.short_window}, 长期={self.long_window}")
    
    def on_bar(self, data, current_date):
        """每个时间点的策略逻辑"""
        super().on_bar(data, current_date)
    
    def on_end(self, data):
        """策略结束时的清理工作"""
        super().on_end(data)
        print("简单移动平均策略结束")
