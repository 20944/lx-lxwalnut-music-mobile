import { memo, useCallback, useMemo } from 'react'
import { View, Text } from 'react-native'

import Slider from '../../components/Slider'
import { useI18n } from '@/lang'
import { useSettingValue } from '@/store/setting/hook'
import settingAction from '@/store/setting/action'
import { useTheme } from '@/store/theme/hook'
import { createStyle } from '@/utils/tools'

const MIN = 13
const MAX = 28
const STEP = 1

export default memo(({ last = false }: { last?: boolean }) => {
  const t = useI18n()
  const theme = useTheme()
  const listFontSize = useSettingValue('common.listFontSize')

  const display = useMemo(() => String(Math.round(listFontSize)), [listFontSize])

  const handleComplete = useCallback((value: number) => {
    settingAction.updateSetting({ 'common.listFontSize': Math.round(value) })
  }, [])

  return (
    <View style={styles.row}>
      <Text style={[styles.label, { color: theme['c-font'] }]} numberOfLines={1}>
        {t('setting_basic_list_font_size')}
      </Text>
      <Slider
        value={listFontSize}
        minimumValue={MIN}
        maximumValue={MAX}
        step={STEP}
        onSlidingComplete={handleComplete}
      />
      <Text style={[styles.value, { color: theme['c-font-label'] }]}>{display}</Text>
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
