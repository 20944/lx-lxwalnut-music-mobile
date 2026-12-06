import { memo, useCallback, useMemo } from 'react'
import { View, Text } from 'react-native'

import Slider from '../../components/Slider'
import { useI18n } from '@/lang'
import { setFontSize } from '@/core/common'
import { useFontSize } from '@/store/common/hook'
import { useTheme } from '@/store/theme/hook'
import { createStyle } from '@/utils/tools'

const MIN = 0.7
const MAX = 1.4
const STEP = 0.05

export default memo(({ last = false }: { last?: boolean }) => {
  const t = useI18n()
  const fontSize = useFontSize()
  const theme = useTheme()

  const percent = useMemo(() => `${Math.round(fontSize * 100)}%`, [fontSize])

  const handleComplete = useCallback((value: number) => {
    setFontSize(Math.round(value / STEP) * STEP)
  }, [])

  return (
    <View style={styles.row}>
      <Text style={[styles.label, { color: theme['c-font'] }]} numberOfLines={1}>
        {t('setting_basic_font_size')}
      </Text>
      <Slider
        value={fontSize}
        minimumValue={MIN}
        maximumValue={MAX}
        step={STEP}
        onSlidingComplete={handleComplete}
      />
      <Text style={[styles.value, { color: theme['c-font-label'] }]}>{percent}</Text>
    </View>
  )
})

const styles = createStyle({
  row: {
    flexDirection: 'row',
    alignItems: 'center',
    paddingLeft: 15,
    paddingRight: 15,
    minHeight: 48,
  },
  label: {
    fontSize: 14,
    flexShrink: 0,
    marginRight: 10,
  },
  value: {
    fontSize: 13,
    width: 46,
    textAlign: 'right',
    flexShrink: 0,
  },
})
