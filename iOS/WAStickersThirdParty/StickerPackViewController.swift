//
// Copyright (c) Meta Platforms, Inc. and affiliates.
// All rights reserved.
//
// This source code is licensed under the BSD-style license found in the
// LICENSE file in the root directory of this source tree.
//

import AVFoundation
import UIKit
import UniformTypeIdentifiers

class StickerPackViewController: UIViewController, UICollectionViewDataSource, UICollectionViewDelegate, UICollectionViewDelegateFlowLayout {

    @IBOutlet private weak var stickerPackPublisherLabel: UILabel!
    @IBOutlet private weak var stickerPackAnimationIcon: UIImageView!
    @IBOutlet private weak var stickersCollectionView: UICollectionView!
    @IBOutlet private weak var bottomCollectionViewConstraint: NSLayoutConstraint!

    private let topMarginInset: CGFloat = 5.0
    private let marginInset: CGFloat = 22
    private let interimMargin: CGFloat = 16.0
    private var itemsPerRow: Int = 4
    private let portraitItems = 4
    private let landscapeItems = 8

    private var portraitConstraints: [NSLayoutConstraint] = []
    private var landscapeConstraints: [NSLayoutConstraint] = []

    private var bottomGradientView: GradientView = GradientView(topColor: UIColor.white.withAlphaComponent(0.0), bottomColor: UIColor.white)
    private var topDivider: UIView = UIView()
    private var soundPlayer: AVAudioPlayer?
    private var pendingSticker: (data: Data, type: ImageDataExtension)?
    private var choosingAudio = false
    private var choosingTrayImage = false

    private var portraitOrientation: Bool {
        let currentOrientation = UIDevice.current.orientation
        return currentOrientation == .portrait || currentOrientation == .faceUp || currentOrientation == .faceDown || currentOrientation == .portraitUpsideDown
    }

    var stickerPack: StickerPack!
    var suggestTrayImage = false

    override func viewDidLoad() {
        super.viewDidLoad()

        if #available(iOS 11.0, *) {
            navigationItem.largeTitleDisplayMode = .always
        }

        if #available(iOS 10.0, *) {
            stickersCollectionView.isPrefetchingEnabled = false
        }
        stickersCollectionView.register(StickerCell.self, forCellWithReuseIdentifier: "StickerCell")
        stickersCollectionView.scrollIndicatorInsets = UIEdgeInsets(top: 0, left: 0, bottom: 10, right: 0)

        itemsPerRow = portraitOrientation ? portraitItems : landscapeItems

        let infoButton: UIButton = UIButton(type: .infoLight)
        infoButton.addTarget(self, action: #selector(infoPressed(button:)), for: .touchUpInside)
        navigationItem.rightBarButtonItems = [UIBarButtonItem(barButtonSystemItem: .add, target: self, action: #selector(importSticker)), UIBarButtonItem(title: "Icona", style: .plain, target: self, action: #selector(importTrayImage)), UIBarButtonItem(customView: infoButton)]

        bottomGradientView.isUserInteractionEnabled = false
        bottomGradientView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(bottomGradientView)

        topDivider.isUserInteractionEnabled = false
        topDivider.backgroundColor = UIColor(red: 164.0/255.0, green: 164.0/255.0, blue: 164.0/255.0, alpha: 1.0).withAlphaComponent(0.2)
        topDivider.alpha = 0.0
        topDivider.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(topDivider)

        let buttonImage: UIImage = UIImage(named: "WALogoIcon")!.withRenderingMode(.alwaysTemplate)
        let shareImage: UIImage = UIImage(named: "ShareIcon")!.withRenderingMode(.alwaysTemplate)

        let addButton: AquaButton = AquaButton(frame: .zero)
        addButton.setTitle("Add to WhatsApp", for: .normal)
        addButton.setImage(buttonImage, for: .normal)
        addButton.addTarget(self, action: #selector(addButtonPressed(button:)), for: .touchUpInside)
        addButton.translatesAutoresizingMaskIntoConstraints = false
        addButton.isEnabled = Interoperability.canSend()
        view.addSubview(addButton)

        let shareButton: GrayRoundedButton = GrayRoundedButton(frame: .zero)
        shareButton.setTitle("Share", for: .normal)
        shareButton.setImage(shareImage, for: .normal)
        shareButton.addTarget(self, action: #selector(shareButtonPressed(button:)), for: .touchUpInside)
        shareButton.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(shareButton)

        stickerPackPublisherLabel.text = "\(stickerPack.publisher) • \(stickerPack.formattedSize)"
        stickerPackAnimationIcon.isHidden = !stickerPack.animated

        let tapGuideLabel: UILabel = UILabel()
        tapGuideLabel.text = "Tap on any sticker to copy or share it"
        tapGuideLabel.font = UIFont.systemFont(ofSize: 15)
        tapGuideLabel.textColor = UIColor(red: 0.6, green: 0.6, blue: 0.6, alpha: 1.0)
        tapGuideLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(tapGuideLabel)

        let buttonSize: CGSize = CGSize(width: 280.0, height: 50.0)
        let buttonLandscapeSize: CGSize = CGSize(width: 250.0, height: 50.0)
        let buttonBottomMargin: CGFloat = 20.0

        guard let view = view else { return }

        // Share button constraints
        view.addConstraint(NSLayoutConstraint(item: view, attribute: .bottomMargin, relatedBy: .equal, toItem: shareButton, attribute: .bottom, multiplier: 1.0, constant: buttonBottomMargin))
        let centerPortraitShareConstraint = NSLayoutConstraint(item: view, attribute: .centerXWithinMargins, relatedBy: .equal, toItem: shareButton, attribute: .centerXWithinMargins, multiplier: 1.0, constant: 0.0)
        let centerLandscapeShareConstraint = NSLayoutConstraint(item: view, attribute: .centerXWithinMargins, relatedBy: .equal, toItem: shareButton, attribute: .centerXWithinMargins, multiplier: 1.0, constant: -buttonSize.width / 2.0 - 5.0)
        portraitConstraints.append(centerPortraitShareConstraint)
        landscapeConstraints.append(centerLandscapeShareConstraint)
        view.addConstraint(centerPortraitShareConstraint)
        view.addConstraint(centerLandscapeShareConstraint)
        let widthPortraitShareConstraint = NSLayoutConstraint(item: shareButton, attribute: .width, relatedBy: .equal, toItem: nil, attribute: .width, multiplier: 1.0, constant: buttonSize.width)
        let widthLandscapeShareConstraint = NSLayoutConstraint(item: shareButton, attribute: .width, relatedBy: .equal, toItem: nil, attribute: .width, multiplier: 1.0, constant: buttonLandscapeSize.width)
        shareButton.addConstraint(widthPortraitShareConstraint)
        shareButton.addConstraint(widthLandscapeShareConstraint)
        portraitConstraints.append(widthPortraitShareConstraint)
        landscapeConstraints.append(widthLandscapeShareConstraint)
        shareButton.addConstraint(NSLayoutConstraint(item: shareButton, attribute: .height, relatedBy: .equal, toItem: nil, attribute: .height, multiplier: 1.0, constant: buttonSize.height))

        // Add button constraints
        let bottomPortraitAddConstraint = NSLayoutConstraint(item: shareButton, attribute: .top, relatedBy: .equal, toItem: addButton, attribute: .bottom, multiplier: 1.0, constant: 7.0)
        let bottomLandscapeAddConstraint = NSLayoutConstraint(item: view, attribute: .bottomMargin, relatedBy: .equal, toItem: addButton, attribute: .bottom, multiplier: 1.0, constant: buttonBottomMargin)
        portraitConstraints.append(bottomPortraitAddConstraint)
        landscapeConstraints.append(bottomLandscapeAddConstraint)
        view.addConstraint(bottomPortraitAddConstraint)
        view.addConstraint(bottomLandscapeAddConstraint)
        let centerPortraitAddConstraint = NSLayoutConstraint(item: view, attribute: .centerXWithinMargins, relatedBy: .equal, toItem: addButton, attribute: .centerXWithinMargins, multiplier: 1.0, constant: 0.0)
        let centerLandscapeAddConstraint = NSLayoutConstraint(item: view, attribute: .centerXWithinMargins, relatedBy: .equal, toItem: addButton, attribute: .centerXWithinMargins, multiplier: 1.0, constant: buttonSize.width / 2.0 + 5.0)
        portraitConstraints.append(centerPortraitAddConstraint)
        landscapeConstraints.append(centerLandscapeAddConstraint)
        view.addConstraint(centerPortraitAddConstraint)
        view.addConstraint(centerLandscapeAddConstraint)
        let widthPortraitAddConstraint = NSLayoutConstraint(item: addButton, attribute: .width, relatedBy: .equal, toItem: nil, attribute: .width, multiplier: 1.0, constant: buttonSize.width)
        let widthLandscapeAddConstraint = NSLayoutConstraint(item: addButton, attribute: .width, relatedBy: .equal, toItem: nil, attribute: .width, multiplier: 1.0, constant: buttonLandscapeSize.width)
        addButton.addConstraint(widthPortraitAddConstraint)
        addButton.addConstraint(widthLandscapeAddConstraint)
        portraitConstraints.append(widthPortraitAddConstraint)
        landscapeConstraints.append(widthLandscapeAddConstraint)
        addButton.addConstraint(NSLayoutConstraint(item: addButton, attribute: .height, relatedBy: .equal, toItem: nil, attribute: .height, multiplier: 1.0, constant: buttonSize.height))

        // Tap guide label constraints
        view.addConstraint(NSLayoutConstraint(item: addButton, attribute: .top, relatedBy: .equal, toItem: tapGuideLabel, attribute: .bottom, multiplier: 1.0, constant: 14.0))
        view.addConstraint(NSLayoutConstraint(item: tapGuideLabel, attribute: .centerXWithinMargins, relatedBy: .equal, toItem: view, attribute: .centerXWithinMargins, multiplier: 1.0, constant: 0.0))
        view.addConstraint(NSLayoutConstraint(item: tapGuideLabel, attribute: .leading, relatedBy: .greaterThanOrEqual, toItem: view, attribute: .leading, multiplier: 1.0, constant: 0.0))
        view.addConstraint(NSLayoutConstraint(item: view, attribute: .trailing, relatedBy: .greaterThanOrEqual, toItem: tapGuideLabel, attribute: .trailing, multiplier: 1.0, constant: 0.0))

        // Collection view constraint
        var bottomCollectionViewConstraint = self.bottomCollectionViewConstraint!
        view.removeConstraint(bottomCollectionViewConstraint)
        bottomCollectionViewConstraint = NSLayoutConstraint(item: tapGuideLabel, attribute: .top, relatedBy: .equal, toItem: stickersCollectionView, attribute: .bottom, multiplier: 1.0, constant: 10.0)
        view.addConstraint(bottomCollectionViewConstraint)

        // Gradient constraints
        view.addConstraint(NSLayoutConstraint(item: bottomGradientView, attribute: .bottom, relatedBy: .equal, toItem: stickersCollectionView, attribute: .bottom, multiplier: 1.0, constant: 0.0))
        view.addConstraint(NSLayoutConstraint(item: bottomGradientView, attribute: .centerXWithinMargins, relatedBy: .equal, toItem: view, attribute: .centerXWithinMargins, multiplier: 1.0, constant: 0.0))
        view.addConstraint(NSLayoutConstraint(item: bottomGradientView, attribute: .width, relatedBy: .equal, toItem: stickersCollectionView, attribute: .width, multiplier: 1.0, constant: 0.0))
        bottomGradientView.addConstraint(NSLayoutConstraint(item: bottomGradientView, attribute: .height, relatedBy: .equal, toItem: nil, attribute: .height, multiplier: 1.0, constant: 50.0))

        // Top divider constraints
        view.addConstraint(NSLayoutConstraint(item: topDivider, attribute: .top, relatedBy: .equal, toItem: stickersCollectionView, attribute: .top, multiplier: 1.0, constant: 0.0))
        view.addConstraint(NSLayoutConstraint(item: topDivider, attribute: .leading, relatedBy: .equal, toItem: view, attribute: .leading, multiplier: 1.0, constant: 0.0))
        view.addConstraint(NSLayoutConstraint(item: topDivider, attribute: .trailing, relatedBy: .equal, toItem: view, attribute: .trailing, multiplier: 1.0, constant: 0.0))
        topDivider.addConstraint(NSLayoutConstraint(item: topDivider, attribute: .height, relatedBy: .equal, toItem: nil, attribute: .height, multiplier: 1.0, constant: 1.0))

        changeConstraints()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        guard suggestTrayImage else { return }
        suggestTrayImage = false
        let alert = UIAlertController(title: "Icona pacchetto", message: "Vuoi scegliere un'immagine per l'icona? Sarà adattata a 96×96 pixel.", preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "Più tardi", style: .cancel))
        alert.addAction(UIAlertAction(title: "Scegli immagine", style: .default) { _ in self.importTrayImage() })
        present(alert, animated: true)
    }

    private func changeConstraints() {
        portraitConstraints.forEach { $0.isActive = portraitOrientation }
        landscapeConstraints.forEach { $0.isActive = !portraitOrientation }
    }

    override func viewWillTransition(to size: CGSize, with coordinator: UIViewControllerTransitionCoordinator) {
        super.viewWillTransition(to: size, with: coordinator)

        itemsPerRow = portraitOrientation ? portraitItems : landscapeItems
        changeConstraints()
    }

    // MARK: Scrollview

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        if scrollView.contentOffset.y > topMarginInset {
            topDivider.alpha = 1.0
        } else {
            topDivider.alpha = 0.0
        }
    }

    func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) {
        if scrollView.contentOffset.y > topMarginInset {
            topDivider.alpha = 1.0
        } else {
            topDivider.alpha = 0.0
        }
    }

    // MARK: Collectionview

    func collectionView(_ collectionView: UICollectionView, layout collectionViewLayout: UICollectionViewLayout, minimumInteritemSpacingForSectionAt section: Int) -> CGFloat {
        return interimMargin
    }

    func collectionView(_ collectionView: UICollectionView, layout collectionViewLayout: UICollectionViewLayout, insetForSectionAt section: Int) -> UIEdgeInsets {
        return UIEdgeInsets(top: topMarginInset, left: marginInset, bottom: 60, right: marginInset)
    }

    func collectionView(_ collectionView: UICollectionView, layout collectionViewLayout: UICollectionViewLayout, sizeForItemAt indexPath: IndexPath) -> CGSize {
        let length = (collectionView.bounds.size.width - marginInset * 2 - interimMargin * CGFloat(itemsPerRow - 1)) / CGFloat(itemsPerRow)
        return CGSize(width: length, height: length)
    }

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        return stickerPack.stickers.count
    }

    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(withReuseIdentifier: "StickerCell", for: indexPath) as! StickerCell
        cell.sticker = stickerPack.stickers[indexPath.row]
        return cell
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        let sticker: Sticker = stickerPack.stickers[indexPath.item]
        let cell = collectionView.cellForItem(at: indexPath)
        showActionSheet(withSticker: sticker, overCell: cell!)
    }

    // MARK: Targets

    @objc private func importTrayImage() {
        choosingTrayImage = true
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.image], asCopy: false)
        picker.delegate = self
        present(picker, animated: true)
    }

    @objc private func importSticker() {
        guard stickerPack.stickers.count < Limits.MaxStickersPerPack else {
            showLibraryMessage("Un pacchetto può contenere al massimo 30 sticker.")
            return
        }
        let types: [UTType] = stickerPack.animated ? [.image, .mpeg4Movie] : [.image]
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: types, asCopy: false)
        picker.delegate = self
        present(picker, animated: true)
    }

    private func showLibraryMessage(_ message: String) {
        let alert = UIAlertController(title: "Sticker", message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .cancel))
        present(alert, animated: true)
    }

    func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        guard let url = urls.first else { return }
        if choosingTrayImage {
            choosingTrayImage = false
            let loading = UIAlertController(title: "Preparazione icona", message: "Attendi…", preferredStyle: .alert)
            loading.addSpinner()
            present(loading, animated: true)
            Task {
                let result: Result<Data, Error>
                do { result = .success(try await Task.detached(priority: .userInitiated) { try StickerImageImporter.trayPNG(url) }.value) }
                catch { result = .failure(error) }
                loading.dismiss(animated: true) {
                    do {
                        self.stickerPack = try StickerLibrary.shared.updateTrayImage(result.get(), for: self.stickerPack)
                        self.stickerPackPublisherLabel.text = "\(self.stickerPack.publisher) • \(self.stickerPack.formattedSize)"
                    } catch { self.showLibraryMessage(error.localizedDescription) }
                }
            }
            return
        }
        if choosingAudio {
            choosingAudio = false
            guard let pending = pendingSticker else { return }
            pendingSticker = nil
            let accessing = url.startAccessingSecurityScopedResource()
            defer { if accessing { url.stopAccessingSecurityScopedResource() } }
            do { try saveSticker(data: pending.data, type: pending.type, audio: Data(contentsOf: url)) }
            catch { showLibraryMessage(error.localizedDescription) }
            return
        }
        if !stickerPack.animated {
            let alert = UIAlertController(title: "Testo meme", message: "Aggiungi una didascalia facoltativa.", preferredStyle: .alert)
            alert.addTextField { $0.placeholder = "Testo"; $0.autocapitalizationType = .sentences }
            alert.addAction(UIAlertAction(title: "Annulla", style: .cancel))
            alert.addAction(UIAlertAction(title: "Continua", style: .default) { _ in
                self.prepareSticker(url: url, caption: String((alert.textFields?.first?.text ?? "").prefix(100)))
            })
            present(alert, animated: true)
        } else {
            prepareSticker(url: url, caption: "")
        }
    }

    func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
        choosingTrayImage = false
        choosingAudio = false
        pendingSticker = nil
    }

    private func prepareSticker(url: URL, caption: String) {
        if stickerPack.animated && url.pathExtension.lowercased() == "mp4" {
            let alert = UIAlertController(title: "Converti video", message: "Saranno usati al massimo i primi 10 secondi. Vuoi includere l'audio del video?", preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "Annulla", style: .cancel))
            alert.addAction(UIAlertAction(title: "Senza audio", style: .default) { _ in self.convertSticker(url: url, caption: caption) })
            alert.addAction(UIAlertAction(title: "Includi audio", style: .default) { _ in self.convertSticker(url: url, caption: caption, includeVideoAudio: true) })
            present(alert, animated: true)
        } else {
            convertSticker(url: url, caption: caption)
        }
    }

    private func convertSticker(url: URL, caption: String, includeVideoAudio: Bool = false) {
        let loading = UIAlertController(title: "Preparazione sticker", message: "Attendi…", preferredStyle: .alert)
        loading.addSpinner()
        present(loading, animated: true)
        let animated = stickerPack.animated
        Task {
            let result: Result<(Data, ImageDataExtension, Data?), Error>
            do {
                let converted = try await Task.detached(priority: .userInitiated) {
                    let (data, type) = try await StickerImageImporter.load(url, animated: animated, caption: caption)
                    let audio = includeVideoAudio ? try await StickerAudioConverter.opus(from: url) : nil
                    return (data, type, audio)
                }.value
                result = .success(converted)
            } catch {
                result = .failure(error)
            }
            loading.dismiss(animated: true) {
                switch result {
                case .success(let (data, type, audio)):
                    if let audio = audio {
                        do { try self.saveSticker(data: data, type: type, audio: audio) }
                        catch { self.showLibraryMessage(error.localizedDescription) }
                    } else {
                        self.offerAudio(data: data, type: type)
                    }
                case .failure(let error): self.showLibraryMessage(error.localizedDescription)
                }
            }
        }
    }

    private func offerAudio(data: Data, type: ImageDataExtension) {
            let alert = UIAlertController(title: "Audio", message: "Vuoi associare un file Opus o M4A compatibile?", preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "Senza audio", style: .default) { _ in
                do { try self.saveSticker(data: data, type: type, audio: nil) }
                catch { self.showLibraryMessage(error.localizedDescription) }
            })
            alert.addAction(UIAlertAction(title: "Scegli audio", style: .default) { _ in
                self.pendingSticker = (data, type)
                self.choosingAudio = true
                let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.data], asCopy: false)
                picker.delegate = self
                self.present(picker, animated: true)
            })
            alert.addAction(UIAlertAction(title: "Annulla", style: .cancel))
            present(alert, animated: true)
    }

    private func saveSticker(data: Data, type: ImageDataExtension, audio: Data?) throws {
        try stickerPack.addSticker(imageData: data, type: type, emojis: nil, accessibilityText: nil, soundData: audio)
        do { try StickerLibrary.shared.save(stickerPack) }
        catch { stickerPack.stickers.removeLast(); throw error }
        stickersCollectionView.reloadData()
        stickerPackPublisherLabel.text = "\(stickerPack.publisher) • \(stickerPack.formattedSize)"
    }

    func showActionSheet(withSticker sticker: Sticker, overCell cell: UICollectionViewCell) {
        var message: String?

        #if DEBUG
        if let emojis = sticker.emojis {
            message = emojis.joined(separator: " ")
        }

        if let accessibilityText = sticker.accessibilityText {
            if let currentMessage = message {
                message = currentMessage + "\n" + accessibilityText
            } else {
                message = accessibilityText
            }
        }
        #endif

        let actionSheet: UIAlertController = UIAlertController(title: "\n\n\n\n\n\n\n", message: message, preferredStyle: .actionSheet)

        actionSheet.popoverPresentationController?.sourceView = cell.contentView
        actionSheet.popoverPresentationController?.permittedArrowDirections = UIPopoverArrowDirection()
        actionSheet.popoverPresentationController?.sourceRect = CGRect(x: cell.contentView.bounds.midX, y: cell.contentView.bounds.midY, width: 0, height: 0)

        actionSheet.addAction(UIAlertAction(title: "Copy to Clipboard", style: .default, handler: { _ in
            sticker.copyToPasteboardAsImage()
        }))
        actionSheet.addAction(UIAlertAction(title: "Share via", style: .default, handler: { _ in
            self.showShareSheet(withSticker: sticker)
        }))
        // AVAudioPlayer can't play Ogg Opus, so the sample only previews M4A sounds.
        // WhatsApp imports and plays both formats.
        if let soundData = sticker.soundData, soundData.type == .m4a {
            actionSheet.addAction(UIAlertAction(title: "Play Sound", style: .default, handler: { _ in
                self.playSound(soundData)
            }))
        }
        actionSheet.addAction(UIAlertAction(title: "Elimina sticker", style: .destructive, handler: { _ in
            guard let index = self.stickersCollectionView.indexPath(for: cell)?.item else { return }
            let removed = self.stickerPack.stickers.remove(at: index)
            do {
                try StickerLibrary.shared.save(self.stickerPack)
                self.stickersCollectionView.reloadData()
                self.stickerPackPublisherLabel.text = "\(self.stickerPack.publisher) • \(self.stickerPack.formattedSize)"
            } catch {
                self.stickerPack.stickers.insert(removed, at: index)
                self.showLibraryMessage(error.localizedDescription)
            }
        }))
        actionSheet.addAction(UIAlertAction(title: "Cancel", style: .cancel))

        if let stickerImage = sticker.imageData.image {
            actionSheet.addImageView(withImage: stickerImage, animated: sticker.imageData.animated)
        }
        present(actionSheet, animated: true)
    }

    func playSound(_ soundData: SoundData) {
        do {
            try AVAudioSession.sharedInstance().setCategory(.playback)
            soundPlayer = try AVAudioPlayer(data: soundData.data)
            soundPlayer?.play()
        } catch {
            print("Can't preview the sticker sound: \(error)")
        }
    }

    func showShareSheet(withSticker sticker: Sticker) {
        guard let image = sticker.imageData.image else { return }

        let shareViewController: UIActivityViewController = UIActivityViewController(activityItems: [image], applicationActivities: nil)
        shareViewController.popoverPresentationController?.sourceView = self.view
        shareViewController.popoverPresentationController?.permittedArrowDirections = UIPopoverArrowDirection()
        shareViewController.popoverPresentationController?.sourceRect = CGRect(x: self.view.bounds.midX, y: self.view.bounds.midY, width: 0, height: 0)
        present(shareViewController, animated: true)
    }

    @objc func infoPressed(button: UIButton) {
        performSegue(withIdentifier: "info", sender: self)
    }

    override func prepare(for segue: UIStoryboardSegue, sender: Any?) {
        if let nc = segue.destination as? UINavigationController,
            let infoVC = nc.viewControllers.first as? StickerPackInfoViewController {
            infoVC.stickerPack = stickerPack
        }
    }

    @objc func addButtonPressed(button: AquaButton) {
        guard stickerPack.stickers.count >= Limits.MinStickersPerPack else {
            showLibraryMessage("Sono necessari almeno 3 sticker per aggiungere il pacchetto a WhatsApp.")
            return
        }
        let loadingAlert: UIAlertController = UIAlertController(title: "Sending to WhatsApp", message: "\n\n", preferredStyle: .alert)
        loadingAlert.addSpinner()
        present(loadingAlert, animated: true)

        stickerPack.sendToWhatsApp { completed in
            loadingAlert.dismiss(animated: true)
        }
    }

    @objc func shareButtonPressed(button: GrayRoundedButton) {
        var stickerImages: [UIImage] = []

        for sticker in stickerPack.stickers {
            if let image = sticker.imageData.image {
                stickerImages.append(image)
            }
        }

        let activityViewController: UIActivityViewController = UIActivityViewController(activityItems: stickerImages, applicationActivities: nil)
        let parentView = button as UIView
        activityViewController.popoverPresentationController?.sourceView = parentView
        activityViewController.popoverPresentationController?.permittedArrowDirections = UIPopoverArrowDirection()
        activityViewController.popoverPresentationController?.sourceRect = CGRect(x: parentView.bounds.midX, y: parentView.bounds.midY, width: 0, height: 0)
        present(activityViewController, animated: true)
    }
}

extension StickerPackViewController: UIDocumentPickerDelegate {}
