import { memo, useCallback, useMemo } from 'react'
import { View } from 'react-native'

import SettingRow from '../../components/SettingRow'
import Slider from '@/components/common/Slider'
import Text from '@/components/common/Text'
import { useI18n } from '@/lang'
import settingAction from '@/store/setting/action'
import { useSettingValue } from '@/store/setting/hook'
import { createStyle } from '@/utils/tools'

const MIN = 13
const MAX = 28
const STEP = 1

const ListFontSize = memo(({ last = false }: { last?: boolean }) => {
  const t = useI18n()
  const listFontSize = useSettingValue('common.listFontSize')
  const value = Math.min(Math.max(listFontSize, MIN), MAX)

  const valueText = useMemo(() => `${value}`, [value])

  const handleChange = useCallback((v: number) => {
    settingAction.updateSetting({ 'common.listFontSize': Math.round(v) })
  }, [])

  return (
    <SettingRow
      label={t('setting_basic_list_font_size')}
      desc={t('setting_basic_list_font_size_desc')}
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

export default ListFontSize
