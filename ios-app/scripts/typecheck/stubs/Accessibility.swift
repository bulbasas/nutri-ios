// The Accessibility framework for scripts/typecheck/check.sh: only what describes a chart for VoiceOver ("Audio Graphs"). See SwiftUI.swift
// for how to add to it.
import Foundation

public protocol AXDataAxisDescriptor: AnyObject {
    // Real: also NSCopying.
    var title: String { get set }
}
public class AXNumericDataAxisDescriptor: AXDataAxisDescriptor {
    public var title: String
    public convenience init(title: String, range: ClosedRange<Double>, gridlinePositions: [Double], valueDescriptionProvider: @escaping (Double) -> String) { self.init(title) }
    init(_ title: String) { self.title = title }
}
public class AXCategoricalDataAxisDescriptor: AXDataAxisDescriptor {
    public var title: String
    public init(title: String, categoryOrder: [String]) { self.title = title }
}
public class AXDataPoint {
    public enum Value { case number(Double), category(String) }
    public convenience init(x: String, y: Double? = nil, additionalValues: [AXDataPoint.Value] = [], label: String? = nil) { self.init() }
    public convenience init(x: Double, y: Double? = nil, additionalValues: [AXDataPoint.Value] = [], label: String? = nil) { self.init() }
    init() {}
}
public class AXDataSeriesDescriptor {
    public init(name: String, isContinuous: Bool, dataPoints: [AXDataPoint]) {}
}
public class AXChartDescriptor {
    public var title: String?
    public var summary: String?
    public var xAxis: any AXDataAxisDescriptor
    public var yAxis: AXNumericDataAxisDescriptor?
    public var series: [AXDataSeriesDescriptor]
    public convenience init(title: String? = nil, summary: String? = nil, xAxis: any AXDataAxisDescriptor, yAxis: AXNumericDataAxisDescriptor? = nil,
                            additionalAxes: [any AXDataAxisDescriptor] = [], series: [AXDataSeriesDescriptor]) {
        self.init(xAxis, yAxis, series)
        self.title = title
        self.summary = summary
    }
    init(_ x: any AXDataAxisDescriptor, _ y: AXNumericDataAxisDescriptor?, _ series: [AXDataSeriesDescriptor]) { xAxis = x; yAxis = y; self.series = series }
}
