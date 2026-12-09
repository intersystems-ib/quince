import {tr} from './i18n';
import type {Match} from './types';

export function injuryEventMessage(match:Match,playerId?:string){
 const player=[...match.homePlayers,...match.awayPlayers].find(p=>p.playerId===playerId);
 return `${player?.name||tr('Un jugador')} se ha lesionado y abandona el campo.`;
}

export function injuryPauseMessage(match:Match){
 const next = match.viewMode === 'result' ? tr('Revisa los cambios y la táctica antes de continuar.') : tr('Selecciona una velocidad para continuar.');
 return `${injuryEventMessage(match,match.pausedPlayerId)} ${next}`;
}
