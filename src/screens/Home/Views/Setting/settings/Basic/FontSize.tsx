import { memo, useCallback, useMemo } from 'react'
import { View } from 'react-native'

import SettingRow from '../../components/SettingRow'
import Slider from '@/components/common/Slider'
import Text from '@/components/common/Text'
import { useI18n } from '@/lang'
import { setFontSize } from '@/core/common'
import { useFontSize } from '@/store/common/hook'
import { createStyle } from '@/utils/tools'

const MIN = 0.7
const MAX = 1.4
const STEP = 0.05

const FontSize = memo(({ last = false }: { last?: boolean }) => {
  const t = useI18n()
  const fontSize = useFontSize()
  const value = Math.min(Math.max(fontSize, MIN), MAX)

  const valueText = useMemo(() => `${Math.round(value * 100)}%`, [value])

  const handleChange = useCallback(
    (v: number) => {
      setFontSize(v)
    },
    []
  )

  return (
    <SettingRow
      label={t('setting_basic_font_size')}
      desc={t('setting_basic_font_size_desc')}
      last={last}
      right={
        <View style={styles.wrap}>
          <Slider
            value={value}
            minimumValue={MIN}
            maximumValue={MAX}
            step={STEP}
            onValueChange={handleChange}
          />
          <Text style={styles.value}>{valueText}</Text>
        </View>
      }
    />
  )
})

const styles = createStyle({
  wrap: {
    flexShrink: 1,
    flexGrow: 1,
    maxWidth: 240,
    alignItems: 'center',
  },
  value: {
    fontSize: 12,
    marginTop: -4,
  },
})

export default FontSize
