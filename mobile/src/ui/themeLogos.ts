import type { ImageSourcePropType } from 'react-native';
import type { ThemeId } from './theme';

export const THEME_LOGOS: Record<ThemeId, ImageSourcePropType> = {
  'kashi-light': require('../../assets/logos/kashi-light.png'),
  'kashi-dark': require('../../assets/logos/kashi-dark.png'),
  'kavir-light': require('../../assets/logos/kavir-light.png'),
  'kavir-dark': require('../../assets/logos/kavir-dark.png'),
  'anar-light': require('../../assets/logos/anar-light.png'),
  'anar-dark': require('../../assets/logos/anar-dark.png'),
  'goy-light': require('../../assets/logos/goy-light.png'),
  'goy-dark': require('../../assets/logos/goy-dark.png'),
};

export function getThemeLogo(id: ThemeId): ImageSourcePropType {
  return THEME_LOGOS[id] ?? THEME_LOGOS['kashi-light'];
}
