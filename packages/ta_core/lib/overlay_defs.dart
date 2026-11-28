import 'package:flutter/material.dart';

enum OverlayKind {
  volumeBars,
  averageDirectionalIndex,
  accumulationDistribution,
  awesomeOscillator,
  aroonUpDown,
  aroonOscillator,
  chaikinMoneyFlow,
  chandeMomentumOscillator,
  cci,
  coppockCurve,
  dpo,
  fisherTransform,
  massIndex,
  randomWalkIndex,
  ppo,
  stochasticOscillator,
  rateOfChange,
  rsi,
  williamsR,
  ulcerIndex,
  positiveVolume,
  periodicalGrowthRate,
  macd,
  negativeVolume,
  onBalanceVolume,
  ravi,
  trailingStopLoss,
  simpleLinearRegression,
  standardDeviation,
  standardError,
  variance,
  pivotPoint,
  deMarkPivotPoint,
  fibonacciReversalSupport,
  fibonacciReversalResistance,
  bollingerBands,
  bollingerBandWidth,
  bollingerBandPercentB,
  chandelierExitLong,
  chandelierExitShort,
  exponentialMa,
  exponentialMaRibbon,
  hullMovingAverage,
  ichimokuCloud,
  kaufmanAdaptiveMa,
  keltnerChannel,
  vwap,
  movingVwap,
  parabolicSar,
  simpleMovingAverage,
  zigZag,
  zeroLagEma,
  averageTrueRange,
  superTrend,
  donchianChannel,
  moneyFlowIndex,
  stochasticRsi,
}

enum LineType { line, pivot, scatter, bar }

class ParamDef {
  final String label;
  final double value;
  final double min;
  final double max;
  final bool isInt;
  const ParamDef(
    this.label,
    this.value,
    this.min,
    this.max, {
    this.isInt = true,
  });
}

class LineDef {
  final String label;
  final String legend;
  final Color color;
  final LineType type;
  const LineDef(
    this.label,
    this.color, {
    String? legend,
    this.type = LineType.line,
  }) : legend = legend ?? label;
}

class OverlayDef {
  final OverlayKind kind;
  final String title;
  final bool separateChart;
  final List<ParamDef> params;
  final List<LineDef> lines;
  const OverlayDef(
    this.kind,
    this.title,
    this.lines, {
    this.separateChart = false,
    this.params = const [],
  });
}

const _tf = 'Timeframe';

/// Every overlay/indicator, in the order shown in the picker.
/// The order of [OverlayDef.lines] is the order `computeOverlay` returns.
final List<OverlayDef> overlayDefs = [
  // ---- drawn on the price chart ----
  OverlayDef(
    OverlayKind.bollingerBands,
    'Bollinger Bands',
    [
      LineDef(
        'Bollinger Bands - Middle',
        Colors.red.shade500,
        legend: 'BB - M',
      ),
      LineDef(
        'Bollinger Bands - Upper',
        Colors.cyan.shade500,
        legend: 'BB - U',
      ),
      LineDef(
        'Bollinger Bands - Lower',
        Colors.blue.shade500,
        legend: 'BB - L',
      ),
    ],
    params: const [ParamDef(_tf, 20, 2, 50)],
  ),
  OverlayDef(
    OverlayKind.chandelierExitLong,
    'Chandelier Exit Long',
    [LineDef('Chandelier Exit Long', Colors.purple.shade500, legend: 'CEL')],
    params: const [ParamDef(_tf, 22, 2, 50), ParamDef('Ratio', 3, 2, 5)],
  ),
  OverlayDef(
    OverlayKind.chandelierExitShort,
    'Chandelier Exit Short',
    [LineDef('Chandelier Exit Short', Colors.purple.shade200, legend: 'CES')],
    params: const [ParamDef(_tf, 22, 2, 50), ParamDef('Ratio', 3, 2, 5)],
  ),
  OverlayDef(
    OverlayKind.donchianChannel,
    'Donchian Channel',
    [
      LineDef(
        'Donchian Channel Middle',
        Colors.blueGrey.shade300,
        legend: 'DC - M',
      ),
      LineDef('Donchian Channel Upper', Colors.teal.shade300, legend: 'DC - U'),
      LineDef('Donchian Channel Lower', Colors.teal.shade300, legend: 'DC - L'),
    ],
    params: const [ParamDef(_tf, 20, 2, 100)],
  ),
  OverlayDef(
    OverlayKind.exponentialMa,
    'Exponential MA',
    [LineDef('Exp Moving Average', Colors.lightBlue.shade300, legend: 'EMA')],
    params: const [ParamDef(_tf, 20, 2, 50)],
  ),
  OverlayDef(OverlayKind.exponentialMaRibbon, 'Exponential MA Ribbon', [
    LineDef('EMA 1', Colors.yellow.shade200),
    LineDef('EMA 2', Colors.yellow.shade500),
    LineDef('EMA 3', Colors.orange.shade200),
    LineDef('EMA 4', Colors.orange.shade300),
    LineDef('EMA 5', Colors.orange.shade400),
    LineDef('EMA 6', Colors.orange.shade500),
    LineDef('EMA 7', Colors.red.shade400),
    LineDef('EMA 8', Colors.red.shade600),
  ]),
  OverlayDef(
    OverlayKind.hullMovingAverage,
    'Hull Moving Average',
    [LineDef('Hull Moving Average', Colors.purple.shade300, legend: 'HMA')],
    params: const [ParamDef(_tf, 7, 2, 20)],
  ),
  OverlayDef(
    OverlayKind.ichimokuCloud,
    'Ichimoku Cloud',
    [
      LineDef(
        'Ich Cloud Leading A',
        Colors.lightGreen.shade300,
        legend: 'Ich Cloud LeadA',
      ),
      LineDef(
        'Ich Cloud Leading B',
        Colors.red.shade200,
        legend: 'Ich Cloud LeadB',
      ),
      LineDef(
        'Ich Cloud Conversion',
        Colors.blue.shade500,
        legend: 'Ich Cloud Conv',
      ),
      LineDef(
        'Ich Cloud Base',
        Colors.purple.shade400,
        legend: 'Ich Cloud Base',
      ),
      LineDef('Ich Cloud Lagging', Colors.white, legend: 'Ich Cloud Lagg'),
    ],
    params: const [
      ParamDef('Conversion period', 9, 2, 50),
      ParamDef('Base period', 26, 2, 50),
      ParamDef('Leading period', 52, 2, 70),
      ParamDef('Lagging period', 26, 2, 50),
    ],
  ),
  OverlayDef(
    OverlayKind.kaufmanAdaptiveMa,
    'Kaufman Adaptive MA',
    [LineDef('Kaufman Adaptive MA', Colors.pink.shade300, legend: 'KAMA')],
    params: const [
      ParamDef('Efficiency ratio', 10, 1, 20),
      ParamDef('Fast', 2, 1, 20),
      ParamDef('Slow', 30, 1, 50),
    ],
  ),
  OverlayDef(
    OverlayKind.keltnerChannel,
    'Keltner Channel',
    [
      LineDef(
        'Keltner Channel Middle',
        Colors.purple.shade500,
        legend: 'KC - M',
      ),
      LineDef(
        'Keltner Channel Upper',
        Colors.yellow.shade700,
        legend: 'KC - U',
      ),
      LineDef(
        'Keltner Channel Lower',
        Colors.yellow.shade700,
        legend: 'KC - L',
      ),
    ],
    params: const [ParamDef(_tf, 12, 2, 50), ParamDef('Ratio', 2, 1, 10)],
  ),
  OverlayDef(
    OverlayKind.vwap,
    'Volume Weighted Average Price',
    [
      LineDef(
        'Volume Weighted Average Price',
        Colors.blue.shade600,
        legend: 'VWAP',
      ),
    ],
    params: const [ParamDef(_tf, 7, 1, 20)],
  ),
  OverlayDef(
    OverlayKind.movingVwap,
    'Moving VWAP',
    [
      LineDef(
        'Moving Vol Weighted Avg Price',
        Colors.red.shade300,
        legend: 'MVWAP',
      ),
    ],
    params: const [ParamDef(_tf, 7, 1, 20)],
  ),
  OverlayDef(
    OverlayKind.parabolicSar,
    'Parabolic SAR',
    [
      LineDef(
        'Parabolic SAR',
        Colors.white,
        legend: 'P SAR',
        type: LineType.scatter,
      ),
    ],
    params: const [
      ParamDef('Acceleration factor', 0.025, 0.005, 0.5, isInt: false),
      ParamDef('Maximum acceleration', 0.05, 0.005, 0.5, isInt: false),
    ],
  ),
  OverlayDef(
    OverlayKind.simpleMovingAverage,
    'Simple Moving Avg',
    [LineDef('Simple Moving Average', Colors.amber.shade700, legend: 'SMA')],
    params: const [ParamDef(_tf, 20, 2, 50)],
  ),
  OverlayDef(
    OverlayKind.superTrend,
    'SuperTrend',
    [
      LineDef('SuperTrend Up', Colors.green.shade400, legend: 'ST Up'),
      LineDef('SuperTrend Down', Colors.red.shade400, legend: 'ST Down'),
    ],
    params: const [
      ParamDef('ATR timeframe', 10, 2, 50),
      ParamDef('Multiplier', 3, 0.5, 10, isInt: false),
    ],
  ),
  OverlayDef(
    OverlayKind.zigZag,
    'ZigZag',
    [LineDef('Zig Zag', Colors.cyan.shade500)],
    params: const [ParamDef('Threshold %', 7, 0.5, 20, isInt: false)],
  ),
  OverlayDef(
    OverlayKind.zeroLagEma,
    'Zero Lag Moving Average',
    [
      LineDef(
        'Zero Lag Expo. Moving Average',
        Colors.cyan.shade500,
        legend: 'ZLEMA',
      ),
    ],
    params: const [ParamDef(_tf, 7, 2, 20)],
  ),
  OverlayDef(
    OverlayKind.trailingStopLoss,
    'Trailing Stop Loss',
    [LineDef('Trailing Stop Loss', Colors.green.shade700, legend: 'TSL')],
    params: const [
      ParamDef('Stop distance', 3, 1, 35),
      ParamDef('Initial stop limit', 21, 1, 45),
    ],
  ),
  OverlayDef(OverlayKind.pivotPoint, 'Pivot Point', [
    LineDef('Pivot', Colors.yellow.shade500, type: LineType.pivot),
    LineDef('R1', Colors.lightGreen.shade500, type: LineType.pivot),
    LineDef('R2', Colors.lightGreen.shade500, type: LineType.pivot),
    LineDef('R3', Colors.lightGreen.shade500, type: LineType.pivot),
    LineDef('S1', Colors.red.shade600, type: LineType.pivot),
    LineDef('S2', Colors.red.shade600, type: LineType.pivot),
    LineDef('S3', Colors.red.shade600, type: LineType.pivot),
  ]),
  OverlayDef(OverlayKind.deMarkPivotPoint, 'DeMark Pivot Point', [
    LineDef('Pivot', Colors.yellow.shade600, type: LineType.pivot),
    LineDef('Resistance', Colors.red.shade700, type: LineType.pivot),
    LineDef('Support', Colors.red.shade700, type: LineType.pivot),
  ]),
  OverlayDef(
    OverlayKind.fibonacciReversalResistance,
    'Fibonacci Reversal Resistance',
    [
      LineDef(
        'Fibonacci Reversal Resistance',
        Colors.blue.shade500,
        type: LineType.pivot,
      ),
      LineDef('Factor 1', Colors.blue.shade500, type: LineType.pivot),
      LineDef('Factor 2', Colors.blue.shade500, type: LineType.pivot),
      LineDef('Factor 3', Colors.blue.shade500, type: LineType.pivot),
      LineDef('Factor 4', Colors.blue.shade500, type: LineType.pivot),
    ],
  ),
  OverlayDef(
    OverlayKind.fibonacciReversalSupport,
    'Fibonacci Reversal Support',
    [
      LineDef(
        'Fibonacci Reversal Support',
        Colors.blue.shade500,
        type: LineType.pivot,
      ),
      LineDef('Factor 1', Colors.blue.shade500, type: LineType.pivot),
      LineDef('Factor 2', Colors.blue.shade500, type: LineType.pivot),
      LineDef('Factor 3', Colors.blue.shade500, type: LineType.pivot),
      LineDef('Factor 4', Colors.blue.shade500, type: LineType.pivot),
    ],
  ),

  // ---- drawn in their own chart below the price chart ----
  OverlayDef(OverlayKind.volumeBars, 'Volume Bars', [
    LineDef('Volume', Colors.blueGrey.shade300, type: LineType.bar),
  ], separateChart: true),
  OverlayDef(
    OverlayKind.averageDirectionalIndex,
    'Average Directional Index',
    [
      LineDef('ADX', Colors.blueGrey.shade50),
      LineDef(
        'Minus Directional Indicator',
        Colors.red.shade400,
        legend: '-DI',
      ),
      LineDef(
        'Plus Directional Indicator',
        Colors.green.shade700,
        legend: '+DI',
      ),
    ],
    separateChart: true,
    params: const [ParamDef(_tf, 14, 2, 35)],
  ),
  OverlayDef(
    OverlayKind.averageTrueRange,
    'Average True Range',
    [LineDef('Average True Range', Colors.orange.shade300, legend: 'ATR')],
    separateChart: true,
    params: const [ParamDef(_tf, 14, 1, 50)],
  ),
  OverlayDef(
    OverlayKind.accumulationDistribution,
    'Accumulation Distribution',
    [
      LineDef(
        'Accumulation Distribution',
        Colors.pink.shade300,
        legend: 'Accum/Distro',
      ),
    ],
    separateChart: true,
  ),
  OverlayDef(
    OverlayKind.awesomeOscillator,
    'Awesome Oscillator',
    [LineDef('Awesome Oscillator', Colors.red.shade300, legend: 'AO')],
    separateChart: true,
    params: const [
      ParamDef('Short timeframe', 5, 1, 40),
      ParamDef('Long timeframe', 34, 1, 40),
    ],
  ),
  OverlayDef(
    OverlayKind.aroonUpDown,
    'Aroon Up/Down',
    [
      LineDef('Aroon Up', Colors.green.shade300),
      LineDef('Aroon Down', Colors.red.shade300),
    ],
    separateChart: true,
    params: const [ParamDef(_tf, 25, 2, 50)],
  ),
  OverlayDef(
    OverlayKind.aroonOscillator,
    'Aroon Oscillator',
    [LineDef('Aroon Oscillator', Colors.cyan.shade500, legend: 'Aroon Osc')],
    separateChart: true,
    params: const [ParamDef(_tf, 14, 2, 50)],
  ),
  OverlayDef(
    OverlayKind.bollingerBandWidth,
    'Bollinger Band Width',
    [
      LineDef(
        'Bollinger Bands Width',
        Colors.cyan.shade700,
        legend: 'BB - Width',
      ),
    ],
    separateChart: true,
    params: const [ParamDef(_tf, 20, 2, 50)],
  ),
  OverlayDef(
    OverlayKind.bollingerBandPercentB,
    'Bollinger Band %B',
    [LineDef('Bollinger Bands % B', Colors.amber.shade500, legend: 'BB %B')],
    separateChart: true,
    params: const [ParamDef(_tf, 20, 2, 50), ParamDef('K', 2, 1, 10)],
  ),
  OverlayDef(
    OverlayKind.chaikinMoneyFlow,
    'Chaikin Money Flow',
    [LineDef('Chaikin Money Flow', Colors.green.shade300, legend: 'CMF')],
    separateChart: true,
    params: const [ParamDef(_tf, 20, 1, 35)],
  ),
  OverlayDef(
    OverlayKind.chandeMomentumOscillator,
    'Chande Momentum Oscillator',
    [
      LineDef(
        'Chande Momentum Oscillator',
        Colors.blue.shade300,
        legend: 'CMO',
      ),
    ],
    separateChart: true,
    params: const [ParamDef(_tf, 9, 1, 35)],
  ),
  OverlayDef(
    OverlayKind.cci,
    'CCI',
    [LineDef('CCI', Colors.brown.shade100)],
    separateChart: true,
    params: const [ParamDef(_tf, 20, 1, 35)],
  ),
  OverlayDef(
    OverlayKind.coppockCurve,
    'Coppock Curve',
    [LineDef('Coppock Curve', Colors.pink.shade600)],
    separateChart: true,
    params: const [
      ParamDef('Long RoC', 14, 1, 35),
      ParamDef('Short RoC', 11, 1, 35),
      ParamDef('WMA', 10, 1, 35),
    ],
  ),
  OverlayDef(
    OverlayKind.dpo,
    'DPO',
    [LineDef('Detrend Price Osci', Colors.blue.shade700, legend: 'DPO')],
    separateChart: true,
    params: const [ParamDef(_tf, 20, 2, 50)],
  ),
  OverlayDef(
    OverlayKind.fisherTransform,
    'Fisher Transform',
    [LineDef('Fisher Transform', Colors.orange.shade500)],
    separateChart: true,
    params: const [ParamDef(_tf, 9, 1, 35)],
  ),
  OverlayDef(
    OverlayKind.macd,
    'MACD',
    [
      LineDef('MACD', Colors.orange.shade500),
      LineDef('EMA(9)', Colors.blue.shade600),
      LineDef('Histogram', Colors.red.shade600, type: LineType.bar),
    ],
    separateChart: true,
    params: const [
      ParamDef('Short timeframe', 12, 1, 35),
      ParamDef('Long timeframe', 26, 1, 45),
    ],
  ),
  OverlayDef(
    OverlayKind.massIndex,
    'Mass Index',
    [LineDef('Mass Index', Colors.blue.shade300)],
    separateChart: true,
    params: const [
      ParamDef('EMA timeframe', 9, 1, 35),
      ParamDef('Sum timeframe', 25, 1, 50),
    ],
  ),
  OverlayDef(
    OverlayKind.moneyFlowIndex,
    'Money Flow Index',
    [LineDef('Money Flow Index', Colors.teal.shade300, legend: 'MFI')],
    separateChart: true,
    params: const [ParamDef(_tf, 14, 2, 50)],
  ),
  OverlayDef(OverlayKind.negativeVolume, 'Negative Volume', [
    LineDef('Negative Volume', Colors.red.shade700, legend: 'NVI'),
  ], separateChart: true),
  OverlayDef(OverlayKind.onBalanceVolume, 'On Balance Volume', [
    LineDef('On Balance Volume', Colors.amber.shade500, legend: 'OBV'),
  ], separateChart: true),
  OverlayDef(
    OverlayKind.periodicalGrowthRate,
    'Periodical Growth Rate',
    [LineDef('Periodical Growth Rate', Colors.blue.shade300, legend: 'PGR')],
    separateChart: true,
    params: const [ParamDef(_tf, 10, 1, 35)],
  ),
  OverlayDef(OverlayKind.positiveVolume, 'Positive Volume', [
    LineDef('Positive Volume', Colors.cyan.shade700, legend: 'PVI'),
  ], separateChart: true),
  OverlayDef(
    OverlayKind.ppo,
    'PPO',
    [
      LineDef(
        'Percentage Price Oscillator',
        Colors.green.shade400,
        legend: 'PPO',
      ),
      LineDef('EMA', Colors.yellow.shade700, legend: 'PPO EMA'),
    ],
    separateChart: true,
    params: const [
      ParamDef('Short term', 12, 2, 52),
      ParamDef('Long term', 26, 2, 52),
      ParamDef('EMA', 9, 2, 24),
    ],
  ),
  OverlayDef(
    OverlayKind.randomWalkIndex,
    'Random Walk Index',
    [
      LineDef('Random Walking High', Colors.green.shade700, legend: 'RWI High'),
      LineDef('Random Walking Low', Colors.red.shade400, legend: 'RWI Low'),
    ],
    separateChart: true,
    params: const [
      ParamDef('High timeframe', 9, 2, 35),
      ParamDef('Low timeframe', 9, 2, 35),
    ],
  ),
  OverlayDef(
    OverlayKind.rateOfChange,
    'Rate Of Change',
    [LineDef('Rate of Change', Colors.blue.shade700, legend: 'ROC')],
    separateChart: true,
    params: const [ParamDef(_tf, 5, 1, 40)],
  ),
  OverlayDef(
    OverlayKind.ravi,
    'RAVI',
    [LineDef('Range Action Verif Index', Colors.cyan.shade400, legend: 'RAVI')],
    separateChart: true,
    params: const [
      ParamDef('Short SMA', 7, 1, 35),
      ParamDef('Long SMA', 65, 30, 100),
    ],
  ),
  OverlayDef(
    OverlayKind.rsi,
    'RSI',
    [LineDef('RSI', Colors.purple.shade600)],
    separateChart: true,
    params: const [ParamDef(_tf, 14, 2, 50)],
  ),
  OverlayDef(
    OverlayKind.simpleLinearRegression,
    'Simple Linear Regression',
    [
      LineDef(
        'Simple Linear Regression',
        Colors.purple.shade400,
        legend: 'SLR',
      ),
    ],
    separateChart: true,
    params: const [ParamDef(_tf, 10, 2, 35)],
  ),
  OverlayDef(
    OverlayKind.standardDeviation,
    'Standard Deviation',
    [LineDef('Standard Deviation', Colors.amber.shade500, legend: 'Std Dev')],
    separateChart: true,
    params: const [ParamDef(_tf, 10, 1, 35)],
  ),
  OverlayDef(
    OverlayKind.standardError,
    'Standard Error',
    [LineDef('Standard Error', Colors.green.shade700, legend: 'Std Err')],
    separateChart: true,
    params: const [ParamDef(_tf, 10, 1, 35)],
  ),
  OverlayDef(
    OverlayKind.stochasticOscillator,
    'Stochastic Oscillator',
    [
      LineDef(
        'Stochastic Osci K',
        Colors.blue.shade600,
        legend: 'Stoch Osci K',
      ),
      LineDef('Stochastic Osci D', Colors.red.shade400, legend: 'Stoch Osci D'),
    ],
    separateChart: true,
    params: const [ParamDef(_tf, 14, 2, 50), ParamDef('SMA', 3, 1, 20)],
  ),
  OverlayDef(
    OverlayKind.stochasticRsi,
    'Stochastic RSI',
    [
      LineDef('Stochastic RSI K', Colors.blue.shade400, legend: 'Stoch RSI K'),
      LineDef(
        'Stochastic RSI D',
        Colors.orange.shade400,
        legend: 'Stoch RSI D',
      ),
    ],
    separateChart: true,
    params: const [
      ParamDef('RSI timeframe', 14, 2, 50),
      ParamDef('Stochastic timeframe', 14, 2, 50),
      ParamDef('K smoothing', 3, 1, 20),
      ParamDef('D smoothing', 3, 1, 20),
    ],
  ),
  OverlayDef(
    OverlayKind.ulcerIndex,
    'Ulcer Index',
    [LineDef('Ulcer Index', Colors.purple.shade300)],
    separateChart: true,
    params: const [ParamDef(_tf, 9, 1, 35)],
  ),
  OverlayDef(
    OverlayKind.variance,
    'Variance',
    [LineDef('Variance', Colors.yellow.shade300)],
    separateChart: true,
    params: const [ParamDef(_tf, 10, 1, 35)],
  ),
  OverlayDef(
    OverlayKind.williamsR,
    'Williams %R',
    [LineDef('Williams % R', Colors.lightBlue.shade700, legend: 'Williams %R')],
    separateChart: true,
    params: const [ParamDef(_tf, 14, 1, 35)],
  ),
];

final Map<OverlayKind, OverlayDef> overlayDefByKind = {
  for (final d in overlayDefs) d.kind: d,
};
