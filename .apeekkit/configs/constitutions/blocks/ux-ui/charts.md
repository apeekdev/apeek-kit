# Charts

## Library

- Recharts (via shadcn/ui `ChartContainer`, `ChartTooltip`, `ChartLegend`)

## Line Charts

- Use `AreaChart` with `Area` component (not `LineChart` / `Line`)
- Interpolation: `type="natural"`
- Each series line must have a vertical gradient fill underneath — opaque at the top, fading to near-transparent at the bottom
- Stroke: solid line in series color
