import Cookies from 'js-cookie';
import { IFrameHelper } from '../sdk/IFrameHelper';
import './sdk';

vi.mock('../sdk/IFrameHelper', () => ({
  IFrameHelper: {
    createFrame: vi.fn(),
    events: { toggleBubble: vi.fn() },
    sendMessage: vi.fn(),
  },
}));

describe('$chatwoot.setUser', () => {
  beforeEach(() => {
    delete window.$chatwoot;
    window.chatwootSettings = {};
    vi.spyOn(Cookies, 'get').mockReturnValue(undefined);
    vi.spyOn(Cookies, 'set').mockImplementation(() => {});

    window.chatwootSDK.run({
      baseUrl: 'https://app.chatwoot.com',
      websiteToken: 'website-token',
    });
  });

  afterEach(() => {
    delete window.$chatwoot;
    delete window.chatwootSettings;
    vi.restoreAllMocks();
  });

  it('triggers a manual campaign in the existing widget', () => {
    window.$chatwoot.hasLoaded = true;
    window.$chatwoot.triggerCampaign(42);

    expect(IFrameHelper.events.toggleBubble).toHaveBeenCalledWith('open');
    expect(IFrameHelper.sendMessage).toHaveBeenCalledWith('trigger-campaign', {
      campaignId: 42,
    });
    expect(IFrameHelper.createFrame).toHaveBeenCalledTimes(1);
  });

  it('ignores invalid manual campaign IDs', () => {
    window.$chatwoot.hasLoaded = true;
    IFrameHelper.sendMessage.mockClear();
    window.$chatwoot.triggerCampaign('42');
    window.$chatwoot.triggerCampaign(0);
    expect(IFrameHelper.sendMessage).not.toHaveBeenCalled();
  });

  it('keeps localized widget text for reloads and updates an open widget', () => {
    const text = {
      title: 'Layanan Pelanggan QuantaX',
      description: 'Ada yang bisa kami bantu?',
      awayReply: 'Kami akan segera membalas pesan Anda.',
    };
    IFrameHelper.sendMessage.mockClear();

    window.$chatwoot.setLocale('id', text);
    expect(window.$chatwoot.locale).toBe('id');
    expect(window.$chatwoot.localizedText).toEqual(text);
    expect(IFrameHelper.sendMessage).not.toHaveBeenCalled();

    window.$chatwoot.hasLoaded = true;
    window.$chatwoot.setLocale('en');
    expect(window.$chatwoot.locale).toBe('en');
    expect(IFrameHelper.sendMessage).toHaveBeenLastCalledWith('set-locale', {
      locale: 'en',
      localizedText: null,
    });
    expect(IFrameHelper.createFrame).toHaveBeenCalledTimes(1);
  });

  it('updates the SDK identity synchronously', () => {
    const user = { name: 'Pranav' };

    const result = window.$chatwoot.setUser('first-user', user);

    expect(result).toBeUndefined();
    expect(window.$chatwoot.identifier).toBe('first-user');
    expect(window.$chatwoot.user).toBe(user);
    expect(IFrameHelper.sendMessage).toHaveBeenCalledWith('set-user', {
      identifier: 'first-user',
      user,
    });
  });

  it('keeps the latest identity after consecutive calls', () => {
    const firstUser = { name: 'First user' };
    const secondUser = { name: 'Second user' };

    window.$chatwoot.setUser('first-user', firstUser);
    window.$chatwoot.setUser('second-user', secondUser);

    expect(window.$chatwoot.identifier).toBe('second-user');
    expect(window.$chatwoot.user).toBe(secondUser);
    expect(IFrameHelper.sendMessage).toHaveBeenLastCalledWith('set-user', {
      identifier: 'second-user',
      user: secondUser,
    });
  });
});
